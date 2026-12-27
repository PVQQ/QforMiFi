"""Loopback-only TLS fixture for the native GFW downloader. Requires GCC and OpenSSL."""
import argparse
from contextlib import contextmanager
import gzip
import os
import shutil
from pathlib import Path
import socketserver
import ssl
import subprocess
import tempfile
import threading
import time


HOST = 'johnshall.github.io'
PATH = '/Shadowrocket-ADBlock-Rules-Forever/sr_top500_banlist.conf'
# A test-only resolver for this one native process. Even a new hostname or a
# redirect must not cause a DNS lookup or an outbound connection.
RESOLVER = r"""
#define _GNU_SOURCE
#include <dlfcn.h>
#include <netdb.h>
#include <stdlib.h>
#include <string.h>
int getaddrinfo(const char *host, const char *port, const struct addrinfo *h, struct addrinfo **out) {
    if (!host || strcmp(host,"johnshall.github.io") || !port || strcmp(port,"443"))
        return EAI_NONAME;
    int (*resolve)(const char *,const char *,const struct addrinfo *,struct addrinfo **)
        = dlsym(RTLD_NEXT,"getaddrinfo");
    struct addrinfo hints = {.ai_family=AF_INET, .ai_socktype=SOCK_STREAM,
                             .ai_flags=AI_NUMERICHOST|AI_NUMERICSERV};
    return resolve("127.0.0.1",getenv("FIXTURE_PORT"),&hints,out);
}
"""


class Handler(socketserver.BaseRequestHandler):
    def handle(self):
        s = self.server
        self.request.settimeout(5)
        try:
            with s.ctx.wrap_socket(self.request, server_side=True) as tls:
                request = b''
                while b'\r\n\r\n' not in request:
                    buf = tls.recv(4096)
                    if not buf or len(request) > 8192:
                        return
                    request += buf
                s.requests.append(request.split(b'\r\n'))
                header = s.header or f'HTTP/1.1 200 OK\r\nContent-Length: {len(s.body)}\r\n'
                wire = (header + 'Connection: close\r\nContent-Type: text/plain\r\n\r\n').encode()
                tls.sendall(wire[:-1])
                tls.sendall(wire[-1:] + s.body)
        except OSError:
            # A rejected certificate or invalid header closes the stream early.
            pass


@contextmanager
def fixture(tmp):
    shim = tmp / 'resolver.so'
    subprocess.run(['gcc', '-shared', '-fPIC', '-x', 'c', '-', '-o', shim, '-ldl'],
                   input=RESOLVER.encode(), check=True)

    def openssl(cmd):
        subprocess.run(['openssl', *cmd.split()], cwd=tmp, check=True, stderr=subprocess.PIPE)

    def root(name):
        openssl(f'req -x509 -newkey rsa:2048 -nodes -days 2 -subj /CN={name} '
                f'-addext basicConstraints=critical,CA:TRUE -keyout {name}.key -out {name}.pem')
        return (tmp / f'{name}.pem').read_bytes()

    trusted, other = root('ca'), root('untrusted')
    openssl(f'req -newkey rsa:2048 -nodes -subj /CN={HOST} -keyout leaf.key -out leaf.csr')
    with socketserver.TCPServer(('127.0.0.1', 0), Handler) as server:
        def context(name):
            (tmp / 'ext').write_text(f'subjectAltName=DNS:{name}\nextendedKeyUsage=serverAuth\n')
            openssl('x509 -req -in leaf.csr -CA ca.pem -CAkey ca.key -CAcreateserial '
                    '-out leaf.pem -days 2 -extfile ext')
            ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
            ctx.load_cert_chain(tmp / 'leaf.pem', tmp / 'leaf.key')
            ctx.set_servername_callback(lambda _, sni, __: server.sni.append(sni))
            return ctx

        server.sni, server.requests = [], []
        server.ctx, server.wrong = context(HOST), context('wrong.invalid')
        server.other, server.header = other, None
        server.body = b'DOMAIN-SUFFIX,proxy.example,Proxy\r\n' * 1500
        env = dict(os.environ, LD_PRELOAD=str(shim), FIXTURE_PORT=str(server.server_address[1]))
        worker = threading.Thread(target=server.serve_forever, args=(.05,), daemon=True)
        worker.start()
        try:
            yield trusted, env, server
        finally:
            server.shutdown()
            worker.join()


def check(cmd, ca, env, server):
    def run(roots=ca):
        result = subprocess.run(cmd, input=roots, env=env, stdout=subprocess.PIPE, timeout=10)
        assert result.returncode >= 0, 'unexpected signal'
        return result

    ok = run()
    assert ok.returncode == 0 and ok.stdout == server.body, (ok.returncode, len(ok.stdout))
    assert server.sni == [HOST] and len(server.requests) == 1
    request = server.requests[0]
    assert request[0] == f'GET {PATH} HTTP/1.1'.encode()
    fields = [line.lower() for line in request]
    assert f'host: {HOST}'.encode() in fields and b'accept-encoding: identity' in fields
    assert run(server.other).returncode != 0
    good = server.ctx
    server.ctx = server.wrong
    assert run().returncode != 0 and len(server.requests) == 1
    server.ctx = good
    n = len(server.body)
    for header in (f'302 Found\r\nLocation: https://{HOST}/elsewhere\r\nContent-Length: {n}',
                   f'200 OK\r\nContent-Length: {n+10}',
                   f'200 OK\r\nContent-Length: {n}\r\nContent-Length: {n}',
                   f'200 OK\r\nContent-Encoding: gzip\r\nContent-Length: {n}',
                   f'200 OK\r\nTransfer-Encoding: chunked\r\nContent-Length: {n}',
                   '200 OK\r\nContent-Length: 123x', '200 OK\r\nContent-Length: 0',
                   '200 OK'):
        server.header = 'HTTP/1.1 ' + header + '\r\n'
        before = len(server.requests)
        assert run().returncode != 0 and len(server.requests) == before + 1, header
    print('GFW HTTPS loopback passed (RSA, SNI, hostname, trust, redirects, malformed and short responses)')


def footprint(pid, run):
    # Sum process PSS and the files staged on tmpfs. The helper executable
    # is a hard link to the dashboard, already resident before the update.
    total = 0
    # Sample only our process group. Some kernels omit task/*/children.
    for stat in Path('/proc').glob('[0-9]*/stat'):
        try:
            if int(stat.read_text().rsplit(')', 1)[1].split()[2]) != pid:
                continue
            fields = (stat.parent / 'smaps_rollup').read_text()
            total += int(fields.split('Pss:')[1].split()[0])
        except (FileNotFoundError, ProcessLookupError, IndexError, PermissionError):
            pass
    for path in run.glob('gfw.*/*'):
        if path.name != 'tool':
            try:
                total += (path.stat().st_size + 1023) // 1024
            except FileNotFoundError:
                pass
    return total


def replay(binary, ca, env, server, feed, rounds):
    # The user opts in by supplying a local copy of the published feed.
    # Use the installed roots plus the test CA. No firewall or client restart.
    server.body = feed.read_bytes()
    for key in ('https_proxy', 'HTTPS_PROXY', 'ALL_PROXY', 'all_proxy'):
        env.pop(key, None)
    root = Path(__file__).resolve().parents[1]
    assert Path('/proc/self/smaps_rollup').is_file() and rounds > 0
    peaks = []
    for _ in range(rounds):
        with tempfile.TemporaryDirectory() as d:
            base, run = Path(d), Path(d) / 'run'
            run.mkdir()
            shutil.copy2(root / 'qformifi/gfw.sh', base)
            roots = (root / 'install.sh').read_bytes().replace(b'\nQFM_ROOTS\n', b'\n' + ca + b'QFM_ROOTS\n')
            (base / 'update.sh').write_bytes(roots)
            (base / 'mifiweb.gz').write_bytes(gzip.compress(binary.read_bytes()))
            shutil.copy2(binary, run / 'mifiweb')
            update = '''base=$1; run=$2; . "$base/gfw.sh"
unlock() { :; }
gfw_mode() { return 1; }
gfw_update'''
            high = 0
            with subprocess.Popen(['sh', '-c', update, 'refresh', base, run], env=env, start_new_session=True) as child:
                while child.poll() is None:
                    high = max(high, footprint(child.pid, run))
                    time.sleep(.0005)
                assert child.returncode == 0
            meta, payload = (base / 'gfw.db').read_bytes().split(b'\n', 1)
            assert len(gzip.decompress(payload).splitlines()) == int(meta.split()[1])
            peaks.append(high)
    print(f'{len(peaks)} HTTPS updates of {len(server.body)} bytes, {meta.decode()}')
    print(f'Sampled peak PSS plus staging in KiB: min={min(peaks)}, max={max(peaks)}')


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--rounds', type=int, default=10)
    parser.add_argument('--binary', type=Path, default=Path(__file__).resolve().parents[1] / 'build/mifiweb')
    parser.add_argument('--feed', type=Path, help='replay this local body and report memory only')
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as d, fixture(Path(d)) as setup:
        command = [args.binary, 'gfw-fetch']
        if args.feed:
            replay(args.binary, *setup, args.feed, args.rounds)
        else:
            check(command, *setup)
