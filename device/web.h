#ifndef MIFI_WEB_H
#define MIFI_WEB_H

#include <stdio.h>
#include <stdint.h>
#include <stdlib.h>
#include <stdbool.h>
#include <string.h>
#include <unistd.h>
#include <sys/socket.h>
#include <arpa/inet.h>
#include <errno.h>
#include <fcntl.h>
#include <sys/stat.h>
#include <signal.h>
#include <time.h>
#include <mbedtls/platform_util.h>

// Transport is local to a forked worker, never exposed as a network protocol.
enum { LIMIT=196608, MAX_HTTP=8192, SESSION_LEN=64, WORKERS=5 };
typedef unsigned char byte;
typedef struct {
    char action[20], token[SESSION_LEN+1];
    uint32_t len;
} Request;
typedef struct { uint32_t status, len; } Reply;
typedef struct {
    uint32_t ip, cert_len, key_len;
    byte cert[1024], key[256];
} Identity;
extern char authority[48];
extern char rundir[256];
int transfer(int fd, void *buf, size_t n, bool write_it);
int random_bytes(void *ctx, byte *p, size_t n);
int identity(Identity *id, struct in_addr ip, bool create);
void fingerprint(const Identity *id);
int change_password(const byte *pwd, size_t len);
int verify_password(const byte *pwd, size_t len);
int backup_cipher(bool encrypt, const byte *pwd, size_t plen, byte *data, size_t *len);
void hex(char *out, const byte *buf, size_t n);
void worker(int conn, int ipc, Identity *id);
enum { MAX_FEED=3*1024*1024 };
int gfw_fetch(void);
int gfw_cli(int argc, char **argv);
bool gfw_match(const char *domain);
int gfw_dns(const char *lan, int port, int direct_port, int proxy_port);
#endif
