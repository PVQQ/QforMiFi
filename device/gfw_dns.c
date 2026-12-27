// Loopback only. dnsmasq remains the LAN listener. Only matched DNS requests
// reach sslocal, which learns their IPs for its transparent TCP/UDP listeners.
#include "web.h"
#include <poll.h>

enum { UDP_SLOTS=24, TCP_SLOTS=8, MAX_DNS=4096, TIMEOUT_MS=5000 };
struct question {
    uint16_t id, type;
    char name[254];
};
struct datagram {
    struct sockaddr_in client;
    struct question q;
    int64_t until;
};
struct stream {
    int client, upstream, requests;
    enum { GET_QUERY, SEND_QUERY, GET_REPLY, SEND_REPLY } state;
    struct question q;
    int64_t until;
    size_t have, need;
    byte frame[2+MAX_DNS];
};
static struct sockaddr_in direct, proxy;

static int64_t now_ms(void) {
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC,&t);
    return t.tv_sec*1000LL + t.tv_nsec/1000000;
}

static uint16_t u16(const byte *p) {
    return (p[0]<<8) | p[1];
}

// Parse only the uncompressed, single IN question. Do not interpret ambiguous
// names (including embedded dots or NULs) as a different domain for routing.
static bool question(const byte *p, size_t n, bool response, struct question *q) {
    if (n<12 || (p[2]&0xf8)!=(response?0x80:0) || u16(p+4)!=1) return false;
    size_t i=12, len=0;
    while (i<n && p[i]) {
        size_t label=p[i++];
        if (label>63 || i+label>n || len+label+(len!=0)>=sizeof q->name) return false;
        if (len) q->name[len++]='.';
        while (label--) {
            byte c=p[i++];
            if (c>='A' && c<='Z') c+='a'-'A';
            if (!(c>='a' && c<='z') && !(c>='0' && c<='9') && c!='-' && c!='_') return false;
            q->name[len++]=c;
        }
    }
    if (i+5>n || u16(p+i+3)!=1) return false;
    q->name[len]=0;
    q->id=u16(p);
    q->type=u16(p+i+1);
    if (response) return true;
    // A forwarded query can also carry one EDNS OPT pseudo-record.
    i+=5;
    if (u16(p+6) || u16(p+8)) return false;
    if (!u16(p+10)) return i==n;
    return u16(p+10)==1 && i+11<=n && !p[i] && u16(p+i+1)==41 && i+11+u16(p+i+9)==n;
}

static bool reply_matches(const byte *p, size_t n, const struct question *sent) {
    struct question got;
    return question(p,n,true,&got) && got.id==sent->id &&
        got.type==sent->type && !strcmp(got.name,sent->name);
}

static bool suffix(const char *name, const char *domain) {
    size_t n=strlen(name), d=strlen(domain);
    return n>=d && (n==d || name[n-d-1]=='.') && !strcmp(name+n-d,domain);
}

// Each outstanding request has a connected socket. Never retry on the other
// path, even if a resolver is down or gives an invalid response.
static int connect_dns(const struct question *q, int type) {
    // Keep reverse lookups local even if the downloaded list is too broad.
    bool via_proxy=q->type!=12 && !suffix(q->name,"in-addr.arpa") &&
        !suffix(q->name,"ip6.arpa") && gfw_match(q->name);
    const struct sockaddr_in *dst=via_proxy?&proxy:&direct;
    int fd=socket(AF_INET,type|SOCK_NONBLOCK,0);
    if (fd>=0 && connect(fd,(const struct sockaddr *)dst,sizeof *dst) &&
        !(type==SOCK_STREAM && errno==EINPROGRESS)) {
        close(fd);
        return -1;
    }
    return fd;
}

static void receive_query(int listener, struct pollfd *fds, struct datagram *slots) {
    byte packet[MAX_DNS+1];
    struct sockaddr_in peer;
    socklen_t size=sizeof peer;
    ssize_t n=recvfrom(listener,packet,sizeof packet,0,(struct sockaddr *)&peer,&size);
    if (n<=0 || n>MAX_DNS) return;
    for (int i=0;i<UDP_SLOTS;i++) {
        if (fds[i].fd>=0) continue;
        struct datagram *s=&slots[i];
        if (!question(packet,n,false,&s->q)) return;
        int fd=connect_dns(&s->q,SOCK_DGRAM);
        if (fd<0) return;
        if (send(fd,packet,n,0)!=n) { close(fd); return; }
        s->client=peer;
        s->until=now_ms()+TIMEOUT_MS;
        fds[i]=(struct pollfd){.fd=fd,.events=POLLIN};
        return;
    }
}

static void receive_reply(int listener, struct pollfd *fd, const struct datagram *s, int64_t now) {
    if (fd->fd<0) return;
    if (now<s->until) {
        if (!fd->revents) return;
        byte packet[MAX_DNS+1];
        ssize_t n=recv(fd->fd,packet,sizeof packet,0);
        if (n<0 && (errno==EAGAIN || errno==EINTR)) return;
        if (n>0) {
            if (n>MAX_DNS || !reply_matches(packet,n,&s->q)) return;
            // Relay TC as-is. A TCP retry is classified on the same index.
            sendto(listener,packet,n,0,(const struct sockaddr *)&s->client,sizeof s->client);
        }
    }
    close(fd->fd);
    fd->fd=-1;
}

static void next_query(struct pollfd *fd, struct stream *s) {
    s->state=GET_QUERY;
    s->have=0;
    s->need=2;
    s->until=now_ms()+TIMEOUT_MS;
    *fd=(struct pollfd){.fd=s->client,.events=POLLIN};
}

static void accept_client(int listener, struct pollfd *fds, struct stream *slots) {
    int client=accept(listener,NULL,NULL);
    if (client<0) return;
    for (int i=0;i<TCP_SLOTS;i++) {
        if (fds[i].fd>=0) continue;
        if (fcntl(client,F_SETFL,O_NONBLOCK)<0) break;
        slots[i].client=client;
        slots[i].upstream=-1;
        slots[i].requests=0;
        next_query(&fds[i],&slots[i]);
        return;
    }
    close(client);
}

// A TCP client may change destinations between requests. Process frames in
// order, including partial prefixes, without blocking unrelated connections.
static bool advance(struct pollfd *fd, struct stream *s) {
    bool reading=fd->events==POLLIN;
    size_t left=s->need-s->have;
    byte *p=s->frame+s->have;
    ssize_t n=reading?recv(fd->fd,p,left,0):send(fd->fd,p,left,MSG_NOSIGNAL);
    if (n<0) return errno==EAGAIN || errno==EINTR;
    if (n==0) return false;
    s->have+=(size_t)n;
    if (s->have<s->need) return true;
    if (reading && s->need==2) {
        size_t len=u16(s->frame);
        if (len<12 || len>MAX_DNS) return false;
        s->need+=len;
        return true;
    }
    s->have=0;
    switch (s->state) {
        case GET_QUERY:
            if (!question(s->frame+2,s->need-2,false,&s->q)) return false;
            s->upstream=connect_dns(&s->q,SOCK_STREAM);
            if (s->upstream<0) return false;
            s->until=now_ms()+TIMEOUT_MS;
            s->state=SEND_QUERY;
            fd->fd=s->upstream;
            fd->events=POLLOUT;
            break;
        case SEND_QUERY:
            s->state=GET_REPLY;
            s->need=2;
            fd->events=POLLIN;
            break;
        case GET_REPLY:
            if (!reply_matches(s->frame+2,s->need-2,&s->q)) return false;
            close(s->upstream);
            s->upstream=-1;
            s->state=SEND_REPLY;
            fd->fd=s->client;
            fd->events=POLLOUT;
            break;
        case SEND_REPLY:
            if (++s->requests>=32) return false;
            next_query(fd,s);
            break;
    }
    return true;
}

static int bind_dns(int port, int type) {
    struct sockaddr_in addr={.sin_family=AF_INET,.sin_port=htons(port),.sin_addr.s_addr=htonl(INADDR_LOOPBACK)};
    int fd=socket(AF_INET,type|SOCK_NONBLOCK,0);
    if (fd<0) return -1;
    int yes=1;
    if (type==SOCK_STREAM) setsockopt(fd,SOL_SOCKET,SO_REUSEADDR,&yes,sizeof yes);
    if (bind(fd,(struct sockaddr *)&addr,sizeof addr) || (type==SOCK_STREAM && listen(fd,TCP_SLOTS))) {
        close(fd);
        return -1;
    }
    return fd;
}

int gfw_dns(const char *lan, int port, int direct_port, int proxy_port) {
    if (port<1 || port>65535 || proxy_port<1 || proxy_port>65535 || !lan ||
        direct_port<1 || direct_port>65535 || inet_pton(AF_INET,lan,&direct.sin_addr)!=1) return 1;
    direct.sin_family=proxy.sin_family=AF_INET;
    direct.sin_port=htons(direct_port);
    proxy.sin_port=htons(proxy_port);
    proxy.sin_addr.s_addr=htonl(INADDR_LOOPBACK);

    static struct datagram udp[UDP_SLOTS];
    static struct stream tcp[TCP_SLOTS];
    struct pollfd fds[2+UDP_SLOTS+TCP_SLOTS], *u=fds+2, *t=u+UDP_SLOTS;
    for (size_t i=0;i<sizeof fds/sizeof fds[0];i++) fds[i]=(struct pollfd){.fd=-1,.events=POLLIN};
    fds[0].fd=bind_dns(port,SOCK_DGRAM);
    fds[1].fd=bind_dns(port,SOCK_STREAM);
    if (fds[0].fd<0 || fds[1].fd<0) return 1;
    for (;;) {
        int64_t now=now_ms(), until=INT64_MAX;
        for (int i=0;i<UDP_SLOTS;i++) if (u[i].fd>=0 && udp[i].until<until) until=udp[i].until;
        for (int i=0;i<TCP_SLOTS;i++) if (t[i].fd>=0 && tcp[i].until<until) until=tcp[i].until;
        int delay=until==INT64_MAX?-1:until>now?(int)(until-now):0;
        if (poll(fds,sizeof fds/sizeof fds[0],delay)<0) {
            if (errno==EINTR) continue;
            return 1;
        }
        now=now_ms();
        for (int i=0;i<UDP_SLOTS;i++) receive_reply(fds[0].fd,&u[i],&udp[i],now);
        for (int i=0;i<TCP_SLOTS;i++) {
            if (t[i].fd<0 || (now<tcp[i].until && (!t[i].revents || advance(&t[i],&tcp[i])))) continue;
            close(tcp[i].client);
            if (tcp[i].upstream>=0) close(tcp[i].upstream);
            t[i].fd=-1;
        }
        if (fds[0].revents&POLLIN) receive_query(fds[0].fd,u,udp);
        if (fds[1].revents&POLLIN) accept_client(fds[1].fd,t,tcp);
    }
}
