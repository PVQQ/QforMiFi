/* QforMiFi IPv6 reachability test. The only payload is a fixed DNS query.
 * Check both transports natively, then through a private sslocal tunnel with
 * no routing ACL. Never infer an IPv6 exit from the server's address family. */
#define _GNU_SOURCE
#include <arpa/inet.h>
#include <errno.h>
#include <signal.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <sys/prctl.h>
#include <sys/socket.h>
#include <sys/wait.h>
#include <unistd.h>

static unsigned char query[] = {
    0,0, 1,0, 0,1, 0,0, 0,0, 0,0,
    3,'o','n','e', 3,'o','n','e', 3,'o','n','e', 3,'o','n','e', 0, 0,1, 0,1
};

static unsigned read16(const unsigned char *b) {
    return ((unsigned)b[0] << 8) | b[1];
}

/* Check ID, flags, question and the first A record. Do not follow pointers
 * supplied by a resolver. A compressed name must point to our question. */
static int valid(const unsigned char *b, size_t n) {
    size_t pos = sizeof query;
    if (n < pos + 2 || read16(b) != read16(query) ||
        (read16(b + 2) & 0xfa0f) != 0x8000 || read16(b+4) != 1 ||
        !read16(b+6) || memcmp(b+12, query+12, pos-12)) return 0;
    if (read16(b+pos) == 0xc00c) pos += 2;
    else {
        const size_t length = sizeof query - 16;
        if (n-pos < length || memcmp(b+pos, query+12, length)) return 0;
        pos += length;
    }
    return n-pos >= 14 && read16(b+pos) == 1 && read16(b+pos+2) == 1 &&
           read16(b+pos+8) == 4 && b[pos+10] == 1 && b[pos+13] == 1 &&
           ((b[pos+11] == 0 && b[pos+12] == 0) ||
            (b[pos+11] == 1 && b[pos+12] == 1));
}

static int exchange(int fd, int stream) {
    unsigned char buf[1024], size[2] = {0, sizeof query};
    ssize_t len;
    if (stream && send(fd, size, 2, MSG_NOSIGNAL) != 2) return 0;
    if (send(fd, query, sizeof query, MSG_NOSIGNAL) != (ssize_t)sizeof query) return 0;
    if (stream) {
        if (recv(fd, size, 2, MSG_WAITALL) != 2) return 0;
        len = read16(size);
        if (len > (ssize_t)sizeof buf || recv(fd, buf, len, MSG_WAITALL) != len) return 0;
    } else len = recv(fd, buf, sizeof buf, 0);
    return len > 0 && valid(buf, (size_t)len);
}

static int check(const struct sockaddr *sa, socklen_t len, int tunnel) {
    for (int stream = 1; stream >= 0; --stream) {
        int fd;
        for (int i=0;; ++i) {
            fd = socket(sa->sa_family, stream ? SOCK_STREAM : SOCK_DGRAM, 0);
            if (fd < 0) return 0;
            if (connect(fd, sa, len) == 0) break;
            int retry = tunnel && stream && errno == ECONNREFUSED && i < 30;
            close(fd);
            if (!retry) return 0;
            usleep(50000);
        }
        ++query[1];
        int ok = exchange(fd, stream);
        close(fd);
        if (!ok) return 0;
    }
    return 1;
}

/* A DNS listener on either port could answer before sslocal finishes
 * starting. Reject occupied ports, but tolerate TCP TIME_WAIT on retries. */
static int available(const struct sockaddr_in *local) {
    for (int stream = 1; stream >= 0; --stream) {
        int fd = socket(AF_INET, stream ? SOCK_STREAM : SOCK_DGRAM, 0);
        if (fd < 0) return 0;
        int one = 1;
        if (stream) setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &one, sizeof one);
        int ok = !bind(fd, (const struct sockaddr *)local, sizeof *local) &&
                 (!stream || !listen(fd, 1));
        close(fd);
        if (!ok) return 0;
    }
    return 1;
}

static int selftest(void) {
    unsigned char b[sizeof query + 16];
    unsigned char answer[] = {192,12, 0,1, 0,1, 0,0,0,60, 0,4, 1,1,1,1};
    memcpy(b, query, sizeof query);
    memcpy(b + sizeof query, answer, sizeof answer);
    b[2] = 0x81; b[7] = 1;
    if (!valid(b, sizeof b)) return 1;
    for (size_t i=0; i<sizeof b; ++i) if (valid(b, i)) return 1;
    b[3] = 3;
    if (valid(b, sizeof b)) return 1;
    b[3] = 0; b[0]++;
    return valid(b, sizeof b);
}

int main(int argc, char **argv) {
    if (argc == 2 && !strcmp(argv[1], "--self-test")) return selftest();
    if (argc != 3) return 1;
    struct sockaddr_in6 direct = {.sin6_family=AF_INET6, .sin6_port=htons(53)};
    struct sockaddr_in local = {.sin_family=AF_INET, .sin_port=htons(60055),
                                .sin_addr.s_addr=htonl(INADDR_LOOPBACK)};
    if (inet_pton(AF_INET6, "2606:4700:4700::1111", &direct.sin6_addr) != 1) return 1;
    pid_t parent = getpid();
    query[0] = (unsigned char)(parent >> 8);
    query[1] = (unsigned char)parent;
    /* Bound the whole test including connect, startup and both DNS replies.
     * The transient tunnel must not survive a timeout or service shutdown. */
    alarm(4);
    if (!check((struct sockaddr *)&direct, sizeof direct, 0)) return 2;
    alarm(6);
    if (!available(&local)) return 3;
    pid_t child = fork();
    if (child < 0) return 1;
    if (!child) {
        if (prctl(PR_SET_PDEATHSIG, SIGKILL) || getppid() != parent) _exit(1);
        execl(argv[1], argv[1], "-c", argv[2], (char *)NULL);
        _exit(1);
    }
    int ok = check((struct sockaddr *)&local, sizeof local, 1);
    if (waitpid(child, NULL, WNOHANG) != 0) return 3;
    kill(child, SIGKILL);
    waitpid(child, NULL, 0);
    return ok ? 0 : 3;
}
