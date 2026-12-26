// Only the fixed operations below can reach the broker. Bodies are stdin data.
#include "web.h"
#include <mbedtls/constant_time.h>
#include <netdb.h>
#include <net/if.h>
#include <poll.h>
#include <sys/file.h>
#include <sys/ioctl.h>
#include <sys/wait.h>
#include <sys/time.h>
#include <sys/resource.h>

char authority[48], rundir[256];
typedef struct { char key[SESSION_LEN+1]; time_t since, seen; } Session;
static Session sessions[4];
static struct { pid_t pid; char action[20]; int rc; } job;
static unsigned job_id;
static pid_t timer;
static time_t blocked;
static int failures;
static struct in_addr manager_ip;
static bool manager_tls;
static volatile sig_atomic_t quit;
static void stop(int sig) { (void)sig; quit=1; }
static time_t clock_s(void) {
    struct timespec now;
    clock_gettime(CLOCK_MONOTONIC,&now);
    return now.tv_sec;
}
static long long clock_ms(void) {
    struct timespec now;
    clock_gettime(CLOCK_MONOTONIC,&now);
    return now.tv_sec*1000LL+now.tv_nsec/1000000;
}

static int ping_server(const char *host, const char *port) {
    alarm(5);
    long long start=clock_ms();
    struct addrinfo hints={.ai_socktype=SOCK_STREAM,.ai_flags=AI_NUMERICSERV}, *addresses;
    if (getaddrinfo(host,port,&hints,&addresses)) return 1;
    int rc=1;
    for (struct addrinfo *a=addresses; a && clock_ms()-start<4000; a=a->ai_next) {
        int fd=socket(a->ai_family,SOCK_STREAM|SOCK_NONBLOCK,0);
        if (fd<0) continue;
        int err=0;
        socklen_t n=sizeof err;
        if (connect(fd,a->ai_addr,a->ai_addrlen)) {
            struct pollfd p={.fd=fd,.events=POLLOUT};
            if (errno!=EINPROGRESS || poll(&p,1,1800)<=0 ||
                getsockopt(fd,SOL_SOCKET,SO_ERROR,&err,&n)) err=1;
        }
        close(fd);
        if (!err) {
            printf("%lld\n",clock_ms()-start);
            rc=0;
            break;
        }
    }
    freeaddrinfo(addresses);
    return rc;
}

static int tempfd(void) {
    char path[300];
    snprintf(path,sizeof path,"%s/.private.XXXXXX",rundir);
    int fd=mkstemp(path);
    if (fd>=0) {
        unlink(path);
        fcntl(fd,F_SETFD,FD_CLOEXEC);
    }
    return fd;
}
static int result(int st) { return WIFEXITED(st)?WEXITSTATUS(st):1; }
static const char *error_code(int rc) {
    switch(rc) {
        case 2:return "invalid";
        case 3:return "boot";
        case 4:return "busy";
        case 5:return "conflict";
        case 7:return "unavailable";
        case 8:return "recovery";
        case 9:return "auth";
        case 10:return "rate";
        default:return "failed";
    }
}
static void reap(void) {
    int st;
    pid_t child;
    while ((child=waitpid(-1,&st,WNOHANG))>0) {
        if (child==timer) timer=0;
        if (child==job.pid) { job.pid=0; job.rc=result(st); }
    }
}

static int execute(const char *action, byte *data, size_t *len, bool async, bool output) {
    int in=tempfd(), out=output?tempfd():open("/dev/null",O_WRONLY|O_CLOEXEC);
    int rc=1, st;
    if (in<0 || out<0 || transfer(in,data,*len,true) || lseek(in,0,SEEK_SET)<0) goto done;
    pid_t child=fork();
    if (child==0) {
        setsid();
        if (dup2(in,0)<0 || dup2(out,1)<0 || !freopen("/dev/null","w",stderr)) _exit(1);
        if (!strcmp(action,"t9info") || !strcmp(action,"t9imei"))
            _exit(t9_about(manager_ip,!strcmp(action,"t9imei")));
        if (!async && output) alarm(60);
        execl("/bin/sh","sh","./web-api.sh",action,(char *)NULL);
        _exit(1);
    }
    *len=0;
    if (child<0) goto done;
    if (async) {
        job.pid=child;
        ++job_id;
        job.rc=0;
        snprintf(job.action,sizeof job.action,"%s",action);
        rc=0;
        goto done;
    }
    while (waitpid(child,&st,0)<0) if (errno!=EINTR) goto done;
    rc=result(st);
    if (!rc && output) {
        off_t n=lseek(out,0,SEEK_END);
        if (n<0 || n>LIMIT || lseek(out,0,SEEK_SET)<0 || transfer(out,data,(size_t)n,false)) rc=1;
        else *len=(size_t)n;
    }
done:
    if (in>=0) close(in);
    if (out>=0) close(out);
    return rc;
}
static Session *session(const char *token) {
    time_t now=clock_s();
    for (size_t i=0;i<4;++i) {
        Session *s=sessions+i;
        if (s->key[0] && !mbedtls_ct_memcmp(s->key,token,SESSION_LEN) &&
            now-s->seen<900 && now-s->since<28800) {
            s->seen=now;
            return s;
        }
    }
    return NULL;
}
static int authenticate(const byte *p,size_t n) {
    if (clock_s()<blocked) return 10;
    if (verify_password(p,n)) {
        if (++failures>=5) { blocked=clock_s()+60; failures=0; return 10; }
        return 9;
    }
    failures=0;
    return 0;
}
static int dispatch(Request *req, byte *data, size_t *len, int *status) {
    const char *action=req->action;
    size_t n=*len;
    *len=0;
    if (!strcmp(action,"login")) {
        int rc=authenticate(data,n);
        if (rc) return rc;
        byte fresh[32];
        if (random_bytes(NULL,fresh,sizeof fresh)) return 1;
        Session *s=sessions;
        for (int i=1;i<4;i++) if (sessions[i].seen<s->seen) s=sessions+i;
        hex(s->key,fresh,sizeof fresh);
        s->since=s->seen=clock_s();
        memcpy(data,s->key,SESSION_LEN);
        *len=SESSION_LEN;
        return 0;
    }
    Session *s=session(req->token);
    if (!s) return 9;
    if (!strcmp(action,"logout")) { memset(s,0,sizeof *s); return 0; }
    if (!strcmp(action,"job")) {
        *len=snprintf((char *)data,256,"id=%u\nstate=%s\naction=%s\nerror=%s\n",job_id,
            job.pid?"running":!job.action[0]?"idle":job.rc?"failed":"done",
            job.action,job.rc?error_code(job.rc):"");
        return 0;
    }
    if (job.pid) return 4;
    if (!strcmp(action,"password") || !strcmp(action,"backup") || !strcmp(action,"restore")) {
        byte *delim=memchr(data,'\n',n);
        if (!delim || delim-data>128 || delim-data<(!strcmp(action,"password") ? 1 : 12)) return 2;
        byte password[128];
        size_t plen=(size_t)(delim-data);
        memcpy(password,data,plen);
        n-=plen+1;
        memmove(data,delim+1,n);
        int rc=2;
        if (!strcmp(action,"password")) {
            rc=authenticate(password,plen);
            if (!rc && change_password(data,n)) rc=2;
            if (!rc) memset(sessions,0,sizeof sessions);
        } else if (!strcmp(action,"backup")) {
            if (n==0) {
                rc=execute("backup",data,len,false,true);
                if (!rc && backup_cipher(true,password,plen,data,len)) rc=2;
            }
        } else if (!backup_cipher(false,password,plen,data,&n)) {
            *len=n;
            rc=execute("restore",data,len,true,false);
            if (!rc) *status=202;
        }
        mbedtls_platform_zeroize(password,sizeof password);
        return rc;
    }
    if (!strcmp(action,"t9imei") && !manager_tls) return 7;
    struct Op { const char *name; size_t max; bool async, output; };
    static const struct Op ops[]={
        {"t9info",0,0,1},{"t9imei",0,0,1},
        {"status",0,0,1},{"rules",0,0,1},{"stats",0,0,1},{"diagnose",0,0,1},
        {"logs",0,0,1},{"nodes",0,0,1},{"ping",3,0,1},{"auto",2,0,0},
        {"put",8300,0,0},{"remove",3,0,0},{"use",3,1,0},{"switch",8193,1,0},
        {"save",65664,1,0},{"start",0,1,0},{"restart",0,1,0},{"stop",0,1,0},{"update",0,1,0}
    };
    for (size_t i=0;i<sizeof ops/sizeof ops[0];i++) {
        const struct Op *op=ops+i;
        if (strcmp(action,op->name)) continue;
        if (n>op->max || memchr(data,0,n) || memchr(data,'\r',n)) return 2;
        if (n && strcmp(action,"save") && (data[n-1]!='\n' || memchr(data,'\n',n-1))) return 2;
        if (op->async) *status=202;
        *len=n;
        return execute(op->name,data,len,op->async,op->output);
    }
    return 2;
}
static void process(int ipc) {
    Request req;
    if (transfer(ipc,&req,sizeof req,false) || req.len>LIMIT ||
        req.action[sizeof req.action-1] || req.token[SESSION_LEN]) return;
    byte *data=calloc(1,LIMIT+1);
    if (!data) return;
    size_t n=req.len;
    if (!transfer(ipc,data,n,false)) {
        int code=200;
        int rc=dispatch(&req,data,&n,&code);
        if (rc) {
            const char *error=error_code(rc);
            code=rc==9?403:rc==10?429:rc==4||rc==5?409:rc==2?400:502;
            n=strlen(error);
            memcpy(data,error,n);
        }
        if (code==202) n=snprintf((char *)data,64,"%u",job_id);
        Reply response={code,n};
        if (!transfer(ipc,&response,sizeof response,true)) transfer(ipc,data,n,true);
    }
    mbedtls_platform_zeroize(data,LIMIT+1);
    free(data);
}

static void timeouts(int fd, int seconds) {
    struct timeval t={.tv_sec=seconds};
    setsockopt(fd,SOL_SOCKET,SO_RCVTIMEO,&t,sizeof t);
    setsockopt(fd,SOL_SOCKET,SO_SNDTIMEO,&t,sizeof t);
}

static bool address_matches(int server, const char *iface, struct in_addr ip) {
    struct ifreq it={0};
    if (strlen(iface)>=IFNAMSIZ) return false;
    strcpy(it.ifr_name,iface);
    return !ioctl(server,SIOCGIFADDR,&it) &&
           ((struct sockaddr_in *)&it.ifr_addr)->sin_addr.s_addr==ip.s_addr;
}

static int serve(Identity *id, const char *iface, struct in_addr ip) {
    manager_ip=ip;
    manager_tls=id!=NULL;
    char lockname[300];
    snprintf(lockname,sizeof lockname,"%s/web.lock",rundir);
    int lock=open(lockname,O_RDWR|O_CREAT|O_CLOEXEC|O_NOFOLLOW,0600);
    if (lock<0 || flock(lock,LOCK_EX|LOCK_NB)) return 1;
    int server=socket(AF_INET,SOCK_STREAM|SOCK_CLOEXEC,0);
    int yes=1;
    if (server<0 || !address_matches(server,iface,ip) ||
        setsockopt(server,SOL_SOCKET,SO_REUSEADDR,&yes,sizeof yes)) return 1;
    if (ip.s_addr!=htonl(INADDR_LOOPBACK) &&
        setsockopt(server,SOL_SOCKET,SO_BINDTODEVICE,iface,strlen(iface)+1)) return 1;
    struct sockaddr_in addr={.sin_family=AF_INET,.sin_addr=ip};
    unsigned port;
    unsigned first=id?8443:8080;
    for (port=first;port<first+10;port++) {
        addr.sin_port=htons(port);
        if (!bind(server,(struct sockaddr *)&addr,sizeof addr)) break;
        if (errno!=EADDRINUSE) return 1;
    }
    if (port>=first+10 || listen(server,8)) return 1;
    snprintf(authority,sizeof authority,"%s:%u",inet_ntoa(ip),port);
    char state[320];
    snprintf(state,sizeof state,"%s/web.url",rundir);
    char pidfile[320], reload[320];
    snprintf(pidfile,sizeof pidfile,"%s/web.pid",rundir);
    snprintf(reload,sizeof reload,"%s/web.reload",rundir);
    FILE *pidout=fopen(pidfile,"w");
    if (!pidout) return 1;
    fprintf(pidout,"%ld\n",(long)getpid());
    fclose(pidout);
    FILE *info=fopen(state,"w");
    if (!info) return 1;
    fprintf(info,"%s://%s/\n",id?"https":"http",authority);
    fclose(info);
    struct pollfd fds[WORKERS+1];
    for (int i=0;i<=WORKERS;i++) fds[i]=(struct pollfd){.fd=-1,.events=POLLIN};
    fds[0].fd=server;
    signal(SIGTERM,stop);
    signal(SIGINT,stop);
    signal(SIGPIPE,SIG_IGN);
    time_t check=0, next=clock_s()+60, restart=0;
    bool resume=false;
    while (!quit) {
        reap();
        if (clock_s()>=check) {
            if (!job.pid && !timer) {
                if (!access(reload,F_OK) && !restart) restart=clock_s()+10;
                if (!address_matches(server,iface,ip) || (restart && clock_s()>=restart)) {
                    resume=true;
                    break;
                }
                if (clock_s()>=next) {
                    next=clock_s()+60;
                    pid_t t=fork();
                    if (!t) {
                        setsid();
                        execl("/bin/sh","sh","./web-api.sh","tick",(char *)NULL);
                        _exit(1);
                    }
                    if (t>0) timer=t;
                }
            }
            check=clock_s()+10;
        }
        int r=poll(fds,WORKERS+1,750);
        if (r<0 && errno==EINTR) continue;
        if (r<0) break;
        for (int i=1;i<=WORKERS;i++) if (fds[i].revents) {
            if (fds[i].revents&POLLIN) process(fds[i].fd);
            close(fds[i].fd);
            fds[i].fd=-1;
        }
        if (!(fds[0].revents&POLLIN)) continue;
        struct sockaddr_in peer;
        socklen_t plen=sizeof peer;
        int conn=accept(server,(struct sockaddr *)&peer,&plen);
        if (conn<0) continue;
        struct ifreq mask={0};
        strcpy(mask.ifr_name,iface);
        if (ioctl(server,SIOCGIFNETMASK,&mask) ||
            !((struct sockaddr_in *)&mask.ifr_netmask)->sin_addr.s_addr ||
            ((peer.sin_addr.s_addr^ip.s_addr)&((struct sockaddr_in *)&mask.ifr_netmask)->sin_addr.s_addr)) {
            close(conn);
            continue;
        }
        fcntl(conn,F_SETFD,FD_CLOEXEC);
        int i=1, pair[2];
        while (i<=WORKERS && fds[i].fd!=-1) ++i;
        if (i>WORKERS || socketpair(AF_UNIX,SOCK_STREAM|SOCK_CLOEXEC,0,pair)) {
            close(conn);
            continue;
        }
        timeouts(pair[0],3);
        pid_t pid=fork();
        if (!pid) {
            signal(SIGTERM,SIG_DFL);
            memset(sessions,0,sizeof sessions);
            close(lock);
            close(pair[0]);
            for (int j=0;j<=WORKERS;j++) if (fds[j].fd>=0) close(fds[j].fd);
            worker(conn,pair[1],id);
            _exit(1);
        }
        close(pair[1]);
        close(conn);
        if (pid<0) close(pair[0]); else fds[i].fd=pair[0];
    }
    close(server);
    if (job.pid) while (waitpid(job.pid,NULL,0)<0 && errno==EINTR) {}
    if (timer) while (waitpid(timer,NULL,0)<0 && errno==EINTR) {}
    unlink(state);
    unlink(pidfile);
    if (resume && !quit) {
        unlink(reload);
        execl("/bin/sh","sh","./web.sh","resume",(char *)NULL);
        return 1;
    }
    return 0;
}

int main(int argc, char **argv) {
    struct rlimit no_core={0,0};
    setrlimit(RLIMIT_CORE,&no_core);
    umask(077);
    if (argc==4 && !strcmp(argv[1],"ping")) return ping_server(argv[2],argv[3]);
    if (argc==2 && !strcmp(argv[1],"reset")) {
        static const byte pass[]="admin";
        if (change_password(pass,sizeof pass-1)) return 1;
        puts("Change it in Tools before sharing Wi-Fi. / 请在共享 Wi-Fi 前到工具中修改管理密码。");
        puts("QforMiFi Web password / 管理密码: admin");
        return 0;
    }
    if (argc<3 || argc>5) return 2;
    struct in_addr ip;
    if (inet_pton(AF_INET,argv[2],&ip)!=1 || !ip.s_addr) return 2;
    uint32_t a=ntohl(ip.s_addr);
    if ((a>>24)!=10 && (a>>20)!=0xac1 && (a>>16)!=0xc0a8 && a!=INADDR_LOOPBACK) return 2;
    Identity id;
    if (!strcmp(argv[1],"identity") || !strcmp(argv[1],"fingerprint")) {
        if (identity(&id,ip,!strcmp(argv[1],"identity"))) return 1;
        fingerprint(&id);
        return 0;
    }
    bool http=access(".web.http",F_OK)==0;
    if (argc!=5 || strcmp(argv[1],"serve") || strlen(argv[4])>=sizeof rundir ||
        argv[4][0]!='/' || (!http && identity(&id,ip,false)) || access(".web.auth",R_OK)) return 1;
    strcpy(rundir,argv[4]);
    return serve(http?NULL:&id,argv[3],ip);
}
