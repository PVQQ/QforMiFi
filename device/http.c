// One HTTP or HTTPS request per unprivileged process. No file serving from the host FS.
#include "web.h"
#include "assets.h"
#include <mbedtls/ssl.h>
#include <mbedtls/net_sockets.h>
#include <grp.h>
#include <sys/prctl.h>

static mbedtls_ssl_context tls;
static int plain=-1;

static int receive(byte *buf, size_t size) {
    if (plain<0) return mbedtls_ssl_read(&tls,buf,size);
    return (int)recv(plain,buf,size,0);
}

static void send_all(const void *buf, size_t n) {
    const byte *p=buf;
    if (plain>=0) {
        if (transfer(plain,(void *)p,n,true)) _exit(1);
        return;
    }
    while (n) {
        int k=mbedtls_ssl_write(&tls,p,n>4096?4096:n);
        if (k<=0) _exit(1);
        n-=k;
        p+=k;
    }
}

static void reply(int code, const char *type, const void *body, size_t n) {
    char header[1024];
    int size=snprintf(header,sizeof header,
        "HTTP/1.1 %d %s\r\nContent-Type: %s\r\nContent-Length: %zu\r\n"
        "Connection: close\r\nCache-Control: no-store\r\nX-Content-Type-Options: nosniff\r\n"
        "X-Frame-Options: DENY\r\nReferrer-Policy: no-referrer\r\n"
        "Content-Security-Policy: default-src 'none'; script-src " SCRIPT_HASHES "; style-src " STYLE_HASH "; "
        "connect-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'\r\n\r\n",
        code,code==200?"OK":code==202?"Accepted":"Error",type,n);
    if (size<=0 || size>=(int)sizeof header) _exit(1);
    send_all(header,(size_t)size);
    send_all(body,n);
    if (plain<0) mbedtls_ssl_close_notify(&tls);
    _exit(0);
}
static void invalid(void) { reply(400,"text/plain","invalid",7); }

static void handle(int ipc) {
    char head[MAX_HTTP+1]={0}, *end=NULL;
    int have=0;
    while (!end && have<MAX_HTTP) {
        int got=receive((byte *)head+have,MAX_HTTP-have);
        if (got<=0) return;
        have+=got;
        end=strstr(head,"\r\n\r\n");
    }
    if (!end) return;
    int prefix=(int)(end+4-head);
    *end=0;
    char *line=strstr(head,"\r\n");
    if (!line) return;
    *line=0;
    line+=2;
    char *path=strchr(head,' ');
    if (!path) return;
    *path++=0;
    char *proto=strchr(path,' ');
    if (!proto || strcmp(proto," HTTP/1.1")) return;
    *proto=0;
    char *host=NULL, *origin=NULL, *length=NULL, *token=NULL, *kind=NULL;
    while (line && *line) {
        char *next=strstr(line,"\r\n");
        if (next) { *next=0; next+=2; }
        char *value=strchr(line,':');
        if (!value || value==line) return;
        *value++=0;
        for (char *p=line; *p; ++p) if ((unsigned char)*p<=32 || *p==127) return;
        while (*value==' ' || *value=='\t') ++value;
        char **field=NULL;
        if (!strcasecmp(line,"Host")) field=&host;
        if (!strcasecmp(line,"Origin")) field=&origin;
        if (!strcasecmp(line,"Content-Length")) field=&length;
        if (!strcasecmp(line,"Content-Type")) field=&kind;
        if (!strcasecmp(line,"X-QforMiFi-Token")) field=&token;
        if (!strcasecmp(line,"Transfer-Encoding") || !strcasecmp(line,"Expect")) invalid();
        if (field) {
            if (*field) invalid();
            *field=value;
        }
        line=next;
    }
    if (!host || strcmp(host,authority)) invalid();
    if (!strcmp(head,"GET")) {
        if (!strcmp(path,"/")) reply(200,"text/html; charset=utf-8",index_html,sizeof index_html);
        reply(404,"text/plain","",0);
    }
    const char *scheme=plain>=0?"http://":"https://";
    size_t prefix_len=strlen(scheme);
    if (strcmp(head,"POST") || strncmp(path,"/ctl/",5) || !length || !*length ||
        strlen(length)>6 || strspn(length,"0123456789")!=strlen(length) ||
        !origin || strncmp(origin,scheme,prefix_len) || strcmp(origin+prefix_len,authority) ||
        !kind || strcmp(kind,"application/octet-stream") || !token) invalid();
    Request msg={0};
    if (strlen(path+5)>=sizeof msg.action || strlen(token)>SESSION_LEN) invalid();
    strcpy(msg.action,path+5);
    strcpy(msg.token,token);
    msg.len=(uint32_t)strtoul(length,NULL,10);
    if (msg.len>LIMIT || (uint32_t)(have-prefix)>msg.len) invalid();
    byte *data=malloc(LIMIT);
    if (!data) return;
    size_t pos=(size_t)(have-prefix);
    memcpy(data,head+prefix,pos);
    while (pos<msg.len) {
        int got=receive(data+pos,msg.len-pos);
        if (got<=0) return;
        pos+=got;
    }
    alarm(100);
    Reply answer;
    if (transfer(ipc,&msg,sizeof msg,true) || transfer(ipc,data,msg.len,true) ||
        transfer(ipc,&answer,sizeof answer,false) || answer.len>LIMIT ||
        transfer(ipc,data,answer.len,false)) return;
    reply(answer.status,"application/octet-stream",data,answer.len);
}

void worker(int conn, int ipc, Identity *id) {
    alarm(12);
    int rng=open("/dev/urandom",O_RDONLY|O_CLOEXEC);
    if (rng<0) return;
    // Keep the listener, configuration and command dispatcher outside the parser.
    if (geteuid()==0 && (chroot(rundir) || chdir("/") || setgroups(0,NULL) ||
                         setgid(65534) || setuid(65534))) return;
    prctl(PR_SET_DUMPABLE,0,0,0,0);
    prctl(PR_SET_NO_NEW_PRIVS,1,0,0,0);
    if (!id) {
        close(rng);
        plain=conn;
        handle(ipc);
        return;
    }
    mbedtls_x509_crt crt;
    mbedtls_x509_crt_init(&crt);
    mbedtls_pk_context key;
    mbedtls_pk_init(&key);
    mbedtls_ssl_config cfg;
    mbedtls_ssl_config_init(&cfg);
    mbedtls_ssl_init(&tls);
    if (mbedtls_x509_crt_parse_der(&crt,id->cert,id->cert_len) ||
        mbedtls_pk_parse_key(&key,id->key,id->key_len,NULL,0,random_bytes,&rng) ||
        mbedtls_ssl_config_defaults(&cfg,MBEDTLS_SSL_IS_SERVER,MBEDTLS_SSL_TRANSPORT_STREAM,
                                    MBEDTLS_SSL_PRESET_DEFAULT)) return;
    mbedtls_ssl_conf_rng(&cfg,random_bytes,&rng);
    if (mbedtls_ssl_conf_own_cert(&cfg,&crt,&key) || mbedtls_ssl_setup(&tls,&cfg)) return;
    mbedtls_net_context net={.fd=conn};
    mbedtls_ssl_set_bio(&tls,&net,mbedtls_net_send,mbedtls_net_recv,NULL);
    if (mbedtls_ssl_handshake(&tls)) return;
    handle(ipc);
}
