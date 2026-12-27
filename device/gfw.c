// The hardware has little writable flash. Sort only the domain fields in RAM,
// then store gzip of the canonical suffix list. Never interpret remote config.
#include "web.h"
#include <sys/mman.h>

enum { MAX_LIST=786432, MAX_NAMES=45000 };
static const char *data;
static uint32_t *offsets, count;

static bool valid(const char *s, size_t n) {
    if (!n || n>253) return false;
    unsigned label=0;
    for (size_t i=0;i<n;i++) {
        char c=s[i];
        if (c=='.') {
            if (!label || s[i-1]=='-') return false;
            label=0;
        } else {
            if (c=='-' && !label) return false;
            if (!(c>='a' && c<='z') && !(c>='0' && c<='9') && c!='_' && c!='-') return false;
            if (++label>63) return false;
        }
    }
    return label && s[n-1]!='-';
}

static int compare(const void *a, const void *b) {
    return strcmp(data+*(const uint32_t *)a,data+*(const uint32_t *)b);
}

static bool contains(const char *name, bool compiling) {
    size_t n=strlen(name);
    uint32_t lo=0,hi=count;
    while (lo<hi) {
        uint32_t mid=lo+(hi-lo)/2;
        const char *s=data+offsets[mid];
        // The mapped list has LF delimiters and no trailing NUL. Stop at LF
        // before reading another byte, even at a page-aligned end of file.
        size_t i=0;
        while (i<n && s[i]==name[i]) i++;
        int cmp=(s[i]==(compiling?0:'\n')?0:s[i])-(unsigned char)name[i];
        if (cmp==0) return true;
        if (cmp<0) lo=mid+1;
        else hi=mid;
    }
    return false;
}

bool gfw_match(const char *name) {
    bool found=false;
    while (name && *name) {
        if (!strcmp(name,"localhost") || !strcmp(name,"local") || !strcmp(name,"lan") ||
            !strcmp(name,"internal") || !strcmp(name,"mobile.hotspot") || !strcmp(name,"hotspot.webui"))
            return false;
        if (!found && contains(name,false)) found=true;
        name=strchr(name,'.');
        if (name) name++;
    }
    return found;
}

static bool load_list(const char *path) {
    int fd=open(path,O_RDONLY|O_NOFOLLOW|O_CLOEXEC);
    struct stat st;
    if (fd<0 || fstat(fd,&st) || !S_ISREG(st.st_mode) || st.st_size<=0 || st.st_size>MAX_LIST)
        return false;
    size_t size=(size_t)st.st_size;
    data=mmap(NULL,size,PROT_READ,MAP_PRIVATE,fd,0);
    close(fd);
    if (data==MAP_FAILED || data[size-1]!='\n') return false;
    offsets=malloc(MAX_NAMES*sizeof *offsets);
    if (!offsets) return false;
    size_t start=0;
    for (size_t i=0;i<size;i++) {
        if (data[i]!='\n') continue;
        if (count==MAX_NAMES || !valid(data+start,i-start)) return false;
        if (count) {
            size_t last=offsets[count-1], len=start-last-1, n=i-start;
            int cmp=memcmp(data+last,data+start,len<n?len:n);
            if (cmp>0 || (!cmp && len>=n)) return false;
        }
        offsets[count++]=(uint32_t)start;
        start=i+1;
    }
    return count!=0;
}

static bool date_ok(const char *p) {
    if (strlen(p)<10 || (p[10] && p[10]!=' ')) return false;
    for (size_t i=0;i<10;i++) {
        if (i==4 || i==7) { if (p[i]!='-') return false; }
        else if (p[i]<'0' || p[i]>'9') return false;
    }
    return true;
}

// Require the fixed publisher's dated, complete Rule section. A truncated
// download, redirect page or change in default policy must not replace a list.
static int compile_list(const char *path) {
    char *buf=malloc(MAX_LIST);
    data=buf;
    offsets=malloc(MAX_NAMES*sizeof *offsets);
    if (!buf || !offsets) return 1;
    char line[4096], date[11]={0};
    size_t used=0,total=0,len=0;
    bool rules=false,done=false;
    int c;
    while ((c=getchar())!=EOF) {
        if (!c || ++total>MAX_FEED || len>=sizeof line-1) return 1;
        if (c!='\n') { line[len++]=(char)c; continue; }
        if (len && line[len-1]=='\r') len--;
        line[len]=0;
        len=0;
        if (!strncmp(line,"# build time: UTC ",18)) {
            if (*date || !date_ok(line+18)) return 1;
            memcpy(date,line+18,10);
        }
        if (!strcasecmp(line,"[Rule]")) {
            if (rules || done) return 1;
            rules=true;
            continue;
        }
        if (!rules || !*line || line[0]=='#' || line[0]==';') continue;
        if (!strcasecmp(line,"FINAL,direct")) { rules=false; done=true; continue; }
        if (!strncasecmp(line,"IP-CIDR,",8) || !strncasecmp(line,"DOMAIN-KEYWORD,",15) ||
            !strncasecmp(line,"RULE-SET,",9)) continue;
        if (strncasecmp(line,"DOMAIN-SUFFIX,",14)) return 1;
        char *s=line+14,*end=strchr(s,',');
        if (!end || strcasecmp(end,",Proxy")) return 1;
        size_t n=(size_t)(end-s);
        for (size_t i=0;i<n;i++) if (s[i]>='A' && s[i]<='Z') s[i]+='a'-'A';
        if (!valid(s,n) || !memchr(s,'.',n) || count>=MAX_NAMES || used+n+1>MAX_LIST) return 1;
        offsets[count++]=(uint32_t)used;
        memcpy(buf+used,s,n);
        used+=n;
        buf[used++]=0;
    }
    if (ferror(stdin) || !done || !*date || !count) return 1;
    qsort(offsets,count,sizeof *offsets,compare);
    FILE *out=fopen(path,"wx");
    if (!out) return 1;
    unsigned kept=0;
    for (uint32_t i=0;i<count;i++) {
        const char *name=data+offsets[i];
        if (i && !strcmp(name,data+offsets[i-1])) continue;
        const char *dot=name;
        while ((dot=strchr(dot,'.')) && !contains(++dot,true)) {}
        if (!dot) {
            if (fprintf(out,"%s\n",name)<0) return 1;
            kept++;
        }
    }
    if (fclose(out) || !kept) return 1;
    printf("%s %u\n",date,kept);
    return 0;
}

static int number(const char *s) {
    if (!*s || strspn(s,"0123456789")!=strlen(s) || strlen(s)>5) return 0;
    int n=atoi(s);
    return n<=65535?n:0;
}

int gfw_cli(int argc, char **argv) {
    if (argc==2 && !strcmp(argv[1],"gfw-fetch")) return gfw_fetch();
    if (argc==3 && !strcmp(argv[1],"gfw-build")) return compile_list(argv[2]);
    if (argc==4 && !strcmp(argv[1],"gfw-check"))
        return !load_list(argv[2]) || count!=(unsigned)number(argv[3]);
    if (argc!=7 || strcmp(argv[1],"gfw-dns")) return 2;
    int port=number(argv[4]),local=number(argv[5]),remote=number(argv[6]);
    if (!port || !local || !remote || !load_list(argv[2])) return 1;
    return gfw_dns(argv[3],port,local,remote);
}
