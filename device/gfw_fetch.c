// Fetch just the published file using the dashboard's TLS library. Do not
// follow redirects or interpret chunking, compression or nested resources.
#include "web.h"
#include <mbedtls/ssl.h>
#include <mbedtls/net_sockets.h>
#include <mbedtls/x509_crt.h>

#define PUBLISHER "johnshall.github.io"
static const char request[]=
    "GET /Shadowrocket-ADBlock-Rules-Forever/sr_top500_banlist.conf HTTP/1.1\r\n"
    "Host: " PUBLISHER "\r\nUser-Agent: QforMiFi\r\n"
    "Accept-Encoding: identity\r\nConnection: close\r\n\r\n";

// GitHub Pages serves the static file with Content-Length. Require all
// advertised bytes even if the parser has already seen the final rule.
static size_t body_size(char *headers) {
    char *line=strstr(headers,"\r\n");
    if (!line || strncmp(headers,"HTTP/1.1 200 ",13)) return 0;
    size_t size=0;
    while (line[2]!='\r') {
        char *name=line+2;
        line=strstr(name,"\r\n");
        if (!line) return 0;
        *line=0;
        char *v=strchr(name,':');
        if (!v || name==v || strcspn(name,"\n\r\t ")<(size_t)(v-name)) return 0;
        *v++=0;
        if (!strcasecmp(name,"Transfer-Encoding") || !strcasecmp(name,"Content-Encoding")) return 0;
        if (strcasecmp(name,"Content-Length")) continue;
        while (*v==' ' || *v=='\t') v++;
        if (size || !*v || strlen(v)>7 || strspn(v,"0123456789")!=strlen(v)) return 0;
        size=strtoul(v,NULL,10);
        if (!size || size>MAX_FEED) return 0;
    }
    return size;
}

static int download(mbedtls_ssl_context *tls) {
    if (mbedtls_ssl_write(tls,(const byte *)request,sizeof request-1)!=(int)sizeof request-1) return 1;
    char buf[MAX_HTTP+1];
    size_t used=0, left=0;
    for (;;) {
        int got=mbedtls_ssl_read(tls,(byte *)buf+used,MAX_HTTP-used);
        if (got<=0) return 1;
        used+=(size_t)got;
        char *body=buf;
        if (!left) {
            buf[used]=0;
            char *end=strstr(buf,"\r\n\r\n");
            if (!end) {
                if (used==MAX_HTTP) return 1;
                continue;
            }
            left=body_size(buf);
            if (!left) return 1;
            body=end+4;
            used-=(size_t)(body-buf);
        }
        if (used>left || transfer(STDOUT_FILENO,body,used,true)) return 1;
        left-=used;
        if (!left) return 0;
        used=0;
    }
}

// One-shot CLI only. The installed updater supplies its public root bundle
// on stdin. Neither the destination nor the trust store comes from the browser.
int gfw_fetch(void) {
    alarm(45);
    static byte roots[49152];
    size_t len=fread(roots,1,sizeof roots,stdin);
    if (!len || len==sizeof roots || ferror(stdin)) return 1;
    mbedtls_x509_crt ca;
    mbedtls_x509_crt_init(&ca);
    mbedtls_net_context net;
    mbedtls_net_init(&net);
    mbedtls_ssl_config cfg;
    mbedtls_ssl_config_init(&cfg);
    mbedtls_ssl_context tls;
    mbedtls_ssl_init(&tls);
    if (mbedtls_x509_crt_parse(&ca,roots,len+1) ||
        mbedtls_ssl_config_defaults(&cfg,MBEDTLS_SSL_IS_CLIENT,MBEDTLS_SSL_TRANSPORT_STREAM,
                                    MBEDTLS_SSL_PRESET_DEFAULT)) return 1;
    mbedtls_ssl_conf_rng(&cfg,random_bytes,NULL);
    mbedtls_ssl_conf_ca_chain(&cfg,&ca,NULL);
    mbedtls_ssl_conf_authmode(&cfg,MBEDTLS_SSL_VERIFY_REQUIRED);
    if (mbedtls_ssl_setup(&tls,&cfg) || mbedtls_ssl_set_hostname(&tls,PUBLISHER) ||
        mbedtls_net_connect(&net,PUBLISHER,"443",MBEDTLS_NET_PROTO_TCP)) return 1;
    mbedtls_ssl_set_bio(&tls,&net,mbedtls_net_send,mbedtls_net_recv,NULL);
    if (mbedtls_ssl_handshake(&tls) || mbedtls_ssl_get_verify_result(&tls)) return 1;
    return download(&tls);
}
