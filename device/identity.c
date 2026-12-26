// Per-device credentials, self-signed certificate and authenticated backups.
#include "web.h"
#include <mbedtls/gcm.h>
#include <mbedtls/pkcs5.h>
#include <mbedtls/sha256.h>
#include <mbedtls/constant_time.h>
#include <mbedtls/x509_crt.h>

#define AUTH ".web.auth"
#define IDFILE ".web.identity"

int transfer(int fd, void *buf, size_t n, bool write_it) {
    byte *p = buf;
    while (n) {
        ssize_t r = write_it ? write(fd, p, n) : read(fd, p, n);
        if (r < 0 && errno == EINTR) continue;
        if (r <= 0) return -1;
        n -= (size_t)r;
        p += r;
    }
    return 0;
}

int random_bytes(void *ctx, byte *p, size_t n) {
    int fd = ctx ? *(int *)ctx : open("/dev/urandom", O_RDONLY|O_CLOEXEC);
    if (fd < 0) return -1;
    int rc = transfer(fd, p, n, false);
    if (!ctx) close(fd);
    return rc;
}

void hex(char *out, const byte *buf, size_t n) {
    for (size_t i=0; i<n; ++i) snprintf(out+2*i, 3, "%02x", buf[i]);
}

static int load(const char *name, void *p, size_t n) {
    int fd = open(name, O_RDONLY|O_NOFOLLOW|O_CLOEXEC);
    if (fd < 0) return -1;
    struct stat s;
    int rc = (fstat(fd,&s) || !S_ISREG(s.st_mode) || s.st_uid!=geteuid() ||
              (s.st_mode&077) || s.st_size!=(off_t)n) ? -1 : transfer(fd,p,n,false);
    close(fd);
    return rc;
}

static int save(const char *name, const void *p, size_t n) {
    char tmp[]=".web.XXXXXX";
    int fd=mkstemp(tmp);
    if (fd<0) return -1;
    int rc = transfer(fd,(void *)p,n,true) || fsync(fd);
    if (close(fd) || rc || rename(tmp,name)) {
        unlink(tmp);
        return -1;
    }
    return 0;
}

int identity(Identity *id, struct in_addr ip, bool create) {
    if (!load(IDFILE,id,sizeof *id) && id->ip==ip.s_addr &&
        id->cert_len && id->cert_len<=sizeof id->cert &&
        id->key_len && id->key_len<=sizeof id->key) return 0;
    if (!create) return -1;
    memset(id,0,sizeof *id);
    id->ip=ip.s_addr;
    byte serial[16];
    if (random_bytes(NULL,serial,sizeof serial)) return -1;
    serial[0] = (serial[0]&0x7f)|1;
    mbedtls_pk_context key;
    mbedtls_pk_init(&key);
    mbedtls_x509write_cert crt;
    mbedtls_x509write_crt_init(&crt);
    mbedtls_x509_san_list san={0};
    san.node.type=MBEDTLS_X509_SAN_IP_ADDRESS;
    san.node.san.unstructured_name.p=(byte *)&ip.s_addr;
    san.node.san.unstructured_name.len=4;
    const char *cn="CN=QforMiFi";
    int rc=-1;
    if (mbedtls_pk_setup(&key,mbedtls_pk_info_from_type(MBEDTLS_PK_ECKEY)) ||
        mbedtls_ecp_gen_key(MBEDTLS_ECP_DP_SECP256R1,mbedtls_pk_ec(key),random_bytes,NULL)) goto done;
    mbedtls_x509write_crt_set_md_alg(&crt,MBEDTLS_MD_SHA256);
    mbedtls_x509write_crt_set_subject_key(&crt,&key);
    mbedtls_x509write_crt_set_issuer_key(&crt,&key);
    // Hotspots can boot with no network or real-time clock.
    if (mbedtls_x509write_crt_set_issuer_name(&crt,cn) ||
        mbedtls_x509write_crt_set_subject_name(&crt,cn) ||
        mbedtls_x509write_crt_set_serial_raw(&crt,serial,sizeof serial) ||
        mbedtls_x509write_crt_set_validity(&crt,"20250101000000","20400101000000") ||
        mbedtls_x509write_crt_set_basic_constraints(&crt,0,-1) ||
        mbedtls_x509write_crt_set_key_usage(&crt,MBEDTLS_X509_KU_DIGITAL_SIGNATURE) ||
        mbedtls_x509write_crt_set_subject_alternative_name(&crt,&san)) goto done;
    int a=mbedtls_x509write_crt_der(&crt,id->cert,sizeof id->cert,random_bytes,NULL);
    int b=mbedtls_pk_write_key_der(&key,id->key,sizeof id->key);
    if (a<=0 || b<=0) goto done;
    id->cert_len=a;
    id->key_len=b;
    memmove(id->cert,id->cert+sizeof id->cert-a,a);
    memmove(id->key,id->key+sizeof id->key-b,b);
    rc=save(IDFILE,id,sizeof *id);
done:
    mbedtls_x509write_crt_free(&crt);
    mbedtls_pk_free(&key);
    return rc;
}

void fingerprint(const Identity *id) {
    byte digest[32];
    if (mbedtls_sha256(id->cert,id->cert_len,digest,0)) exit(1);
    printf("Certificate SHA-256: ");
    for (int j=0; j<32; j++) printf("%s%02X",j?":":"",digest[j]);
    putchar('\n');
}

static int derive(const byte *pwd, size_t len, const byte *salt, byte *out) {
    if (!len || len>128) return -1;
    for (size_t i=0; i<len; ++i) if (pwd[i]<32 || pwd[i]==127) return -1;
    return mbedtls_pkcs5_pbkdf2_hmac_ext(MBEDTLS_MD_SHA256,pwd,len,salt,16,600000,32,out);
}

int change_password(const byte *pwd, size_t len) {
    byte record[48];
    if (random_bytes(NULL,record,16) || derive(pwd,len,record,record+16)) return -1;
    int rc=save(AUTH,record,sizeof record);
    mbedtls_platform_zeroize(record,sizeof record);
    return rc;
}

int verify_password(const byte *pwd, size_t len) {
    byte record[48], key[32];
    int rc=load(AUTH,record,sizeof record) || derive(pwd,len,record,key) ||
           mbedtls_ct_memcmp(record+16,key,32);
    mbedtls_platform_zeroize(key,sizeof key);
    mbedtls_platform_zeroize(record,sizeof record);
    return rc;
}

// File v1: magic (4), salt (16), IV (12), tag (16) and ciphertext.
int backup_cipher(bool encrypt, const byte *pwd, size_t plen, byte *data, size_t *len) {
    byte key[32];
    int rc=-1;
    mbedtls_gcm_context gcm;
    mbedtls_gcm_init(&gcm);
    if (encrypt) {
        if (*len>LIMIT-48) goto done;
        memmove(data+48,data,*len);
        memcpy(data,"QMF1",4);
        if (random_bytes(NULL,data+4,28)) goto done;
    } else if (*len<=48 || memcmp(data,"QMF1",4)) goto done;
    if (plen<12 || derive(pwd,plen,data+4,key) ||
        mbedtls_gcm_setkey(&gcm,MBEDTLS_CIPHER_ID_AES,key,256)) goto done;
    if (encrypt) {
        rc=mbedtls_gcm_crypt_and_tag(&gcm,MBEDTLS_GCM_ENCRYPT,*len,data+20,12,data,32,
                                       data+48,data+48,16,data+32);
        *len+=48;
    } else {
        byte *clear=malloc(*len-48);
        if (!clear) goto done;
        *len-=48;
        rc=mbedtls_gcm_auth_decrypt(&gcm,*len,data+20,12,data,32,data+32,16,data+48,clear);
        if (!rc) memcpy(data,clear,*len);
        mbedtls_platform_zeroize(clear,*len);
        free(clear);
    }
done:
    mbedtls_gcm_free(&gcm);
    mbedtls_platform_zeroize(key,sizeof key);
    return rc;
}
