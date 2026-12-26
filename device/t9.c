// One local request to the factory About page. Never relay its raw response.
#include <arpa/inet.h>
#include <ctype.h>
#include <signal.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

typedef struct {
    char *result, *model, *imei, *software, *firmware, *web;
    bool data, flat;
    char digits[16];
} About;

static void spaces(char **p) {
    while (**p && strchr(" \r\n\t", **p)) ++*p;
}

// Leave escapes intact. Only plain ASCII identifiers can pass the output filters.
static char *quoted(char **p) {
    if (**p!='"') return NULL;
    char *s=++*p;
    while (**p!='"') {
        if ((unsigned char)**p<32) return NULL;
        if (**p=='\\') {
            ++*p;
            if (!**p || !strchr("\"\\/bfnrtu",**p)) return NULL;
            if (**p=='u') {
                for (int i=0;i<4;i++) {
                    ++*p;
                    if (!isxdigit((unsigned char)**p)) return NULL;
                }
            }
        }
        ++*p;
    }
    *(*p)++=0;
    return s;
}

// Firmware uses a flat object or a single data envelope. Skip unrelated values,
// including nested diagnostics. Never match field names inside quoted values.
enum Scope { IGNORE, ROOT, DATA };
static bool object(char **p, About *a, enum Scope scope, int depth) {
    if (depth>8 || (**p!='{' && **p!='[')) return false;
    bool array=**p=='[';
    char end=array?']':'}';
    ++*p;
    spaces(p);
    if (**p==end) { ++*p; return true; }
    for (;;) {
        char **slot=NULL;
        bool data=false;
        if (!array) {
            char *key=quoted(p);
            if (!key) return false;
            spaces(p);
            if (**p!=':') return false;
            ++*p;
            spaces(p);
            if (scope==ROOT && !strcmp(key,"result")) slot=&a->result;
            if (scope==ROOT && !strcmp(key,"data")) data=true;
            if (scope!=IGNORE) {
                if (!strcmp(key,"model")) slot=&a->model;
                if (!strcmp(key,"imei")) slot=&a->imei;
                if (!strcmp(key,"software_version")) slot=&a->software;
                if (!strcmp(key,"firmware_version")) slot=&a->firmware;
                if (!strcmp(key,"web_app_version")) slot=&a->web;
                if (scope==ROOT && slot && slot!=&a->result) a->flat=true;
            }
        }
        if (data) {
            if (a->data || **p!='{') return false;
            a->data=true;
            if (!object(p,a,DATA,depth+1)) return false;
        } else if (**p=='"') {
            char *v=quoted(p);
            if (!v || (slot && *slot)) return false;
            if (slot) *slot=v;
        } else if (**p=='{' || **p=='[') {
            if (slot || !object(p,a,IGNORE,depth+1)) return false;
        } else {
            char *v=*p;
            while (**p && !strchr(" \r\n\t,]}",**p)) ++*p;
            size_t n=(size_t)(*p-v);
            if (!n) return false;
            if (slot) {
                // Accept numeric IMEIs only when exactly 15 digits, never floats.
                if (slot!=&a->imei || *slot || n!=15 || strspn(v,"0123456789")!=n) return false;
                memcpy(a->digits,v,15);
                *slot=a->digits;
            } else if (!((n==4 && (!memcmp(v,"null",4) || !memcmp(v,"true",4))) ||
                       (n==5 && !memcmp(v,"false",5)) || strspn(v,"0123456789.eE+-")==n)) return false;
        }
        spaces(p);
        if (**p==end) { ++*p; return true; }
        if (**p!=',') return false;
        ++*p;
        spaces(p);
    }
}

static bool version(const char *s) {
    if (!s || strncmp(s,"R717F21.FR.",11)) return false;
    s+=11;
    if (*s=='M' || *s=='A') ++s;
    size_t n=strspn(s,"0123456789");
    return n>=1 && n<=6 && !s[n];
}

static int report(char *body, bool full) {
    About a={0};
    spaces(&body);
    if (*body!='{' || !object(&body,&a,ROOT,0)) return 7;
    spaces(&body);
    if (*body || (a.data && a.flat) || (a.result && strcmp(a.result,"S_OK")) ||
        (a.model && strcmp(a.model,"Franklin R717") && strcmp(a.model,"R717") &&
         strcmp(a.model,"Franklin T9") && strcmp(a.model,"T9")) ||
        (!version(a.software) && !version(a.firmware) && !version(a.web))) return 7;
    if (!a.imei || strlen(a.imei)!=15 || strspn(a.imei,"0123456789")!=15 ||
        !strcmp(a.imei,"000000000000000")) return 7;
    if (full) printf("imei=%.15s\n",a.imei);
    else printf("last4=%.4s\n",a.imei+11);
    if (version(a.software)) printf("software=%s\n",a.software);
    if (version(a.firmware)) printf("firmware=%s\n",a.firmware);
    if (version(a.web)) printf("web=%s\n",a.web);
    return fflush(stdout)==0 ? 0 : 7;
}

static int fetch_about(struct in_addr ip, unsigned short port, bool full) {
    alarm(3);
    FILE *f=fopen("model","r");
    if (!f) return 7;
    char model[8]={0};
    size_t n=fread(model,1,sizeof model,f);
    fclose(f);
    if (!((n==2 && !memcmp(model,"t9",2)) || (n==3 && !memcmp(model,"t9\n",3)))) return 7;
    // SO_BINDTODEVICE keeps this on the host even if the LAN address changes.
    struct sockaddr_in dst={.sin_family=AF_INET,.sin_port=htons(port),.sin_addr=ip};
    int fd=socket(AF_INET,SOCK_STREAM|SOCK_CLOEXEC,0);
    if (fd<0) return 7;
    if ((ip.s_addr!=htonl(INADDR_LOOPBACK) && setsockopt(fd,SOL_SOCKET,SO_BINDTODEVICE,"lo",3)) ||
        connect(fd,(struct sockaddr *)&dst,sizeof dst)) { close(fd); return 7; }
    const char body[]="{\"command\":\"load\",\"params\":\"null\"}";
    if (dprintf(fd,"POST /cgi-bin/about.index.cgi HTTP/1.0\r\nHost: %s\r\n"
                "Content-Type: application/json\r\nContent-Length: %zu\r\n"
                "Connection: close\r\n\r\n%s",inet_ntoa(ip),sizeof body-1,body)<0) {
        close(fd);
        return 7;
    }
    char response[32768];
    n=0;
    while (n<sizeof response-1) {
        ssize_t got=read(fd,response+n,sizeof response-1-n);
        if (got<0) { close(fd); return 7; }
        if (!got) break;
        n+=(size_t)got;
    }
    close(fd);
    response[n]=0;
    if (n==sizeof response-1 || memchr(response,0,n) ||
        (strncmp(response,"HTTP/1.0 200 ",13) && strncmp(response,"HTTP/1.1 200 ",13))) return 7;
    char *sep=strstr(response,"\r\n\r\n");
    if (!sep) return 7;
    *sep=0;
    for (char *line=strtok(response,"\r\n");line;line=strtok(NULL,"\r\n")) {
        if (!strncasecmp(line,"Transfer-Encoding:",18)) return 7;
        if (!strncasecmp(line,"Content-Length:",15)) {
            char *end;
            unsigned long len=strtoul(line+15,&end,10);
            if (*end || len!=n-(size_t)(sep+4-response)) return 7;
        }
    }
    return report(sep+4,full);
}

// Called only in a short-lived child of the authenticated manager.
int t9_about(struct in_addr ip, bool full) {
    return fetch_about(ip,80,full);
}
