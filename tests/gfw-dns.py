"""Local UDP and TCP tests for the Shadowsocks GFW DNS relay, no public queries."""
import argparse
from contextlib import ExitStack
from pathlib import Path
from select import select
import socket
import struct
import subprocess
import tempfile
import time


HOST = '127.0.0.1'


def endpoints(stack):
    for _ in range(20):
        tcp = stack.enter_context(socket.socket())
        tcp.bind((HOST, 0))
        udp = stack.enter_context(socket.socket(type=socket.SOCK_DGRAM))
        try:
            udp.bind(tcp.getsockname())
        except OSError:
            continue
        tcp.listen(4)
        tcp.settimeout(2)
        udp.settimeout(2)
        return tcp, udp
    raise AssertionError("no free loopback port")


def query(name, qtype=1, qclass=1, edns=False):
    qname = b''.join(bytes([len(x)]) + x.encode() for x in name.split('.') if x) + b'\0'
    opt = struct.pack('!BHHIH', 0, 41, 1232, 0, 0) if edns else b''
    return (struct.pack('!6H', 55, 256, 1, 0, 0, int(edns)) + qname +
            struct.pack('!2H', qtype, qclass) + opt)


def answer(q, truncated=False):
    return q[:2] + bytes([0x83 if truncated else 0x81, 0x80]) + q[4:]


def frame(q):
    return struct.pack('!H', len(q)) + q


def read(conn, n):
    data = b''
    while len(data) < n:
        b = conn.recv(n - len(data))
        assert b
        data += b
    return data


def quiet(*listeners):
    assert not select(listeners, [], [], .1)[0], 'unexpected forwarding or response'


def connect(addr):
    return socket.create_connection(addr, timeout=2)


def check_udp(addr, direct, proxy):
    with ExitStack() as stack:
        def client():
            c = stack.enter_context(socket.socket(type=socket.SOCK_DGRAM))
            c.settimeout(2)
            c.connect(addr)
            return c

        a = client()
        q = query('proxy.example')
        for bad in (q[:12], q + q, answer(q), q[:5] + b'\x02' + q[6:] + q[12:],
                    query('proxy.example', qclass=3), query('p\0xy.proxy.example'),
                    query('x' * 64 + '.proxy.example'), q[:12] + b'\xc0\x0c' + q[-4:],
                    q[:12] + b'\rproxy.example\x00' + q[-4:], q + bytes(4096)):
            a.send(bad)
        quiet(direct, proxy)

        # Simultaneous queries share the same DNS ID. Replies arrive in reverse
        # order, and only the original client should receive each response.
        pending = {}
        for n in range(8):
            c = client()
            q = query(f'cdn{n}.PrOxY.Example', 28 if n % 2 else 1, edns=n % 3 == 0)
            c.send(q)
            pending[q] = c
        replies = [proxy.recvfrom(4096) for _ in pending]
        for q, peer in replies[::-1]:
            assert q in pending
            proxy.sendto(answer(query('other.proxy.example')), peer)
            proxy.sendto(b'\x99' + answer(q)[1:], peer)
            # The wrong qtype, name or class is never an answer to this query.
            pos = q.index(0, 12) + 1
            proxy.sendto(answer(q[:pos] + b'\0\x0f' + q[pos+2:]), peer)
            proxy.sendto(answer(q[:pos+2] + b'\0\x03' + q[pos+4:]), peer)
            direct.sendto(answer(q), peer)  # unexpected resolver
        quiet(*pending.values(), direct)
        for q, peer in replies[::-1]:
            proxy.sendto(answer(q), peer)
            assert pending.pop(q).recv(4096) == answer(q)
        assert not pending

        for q in (query('notproxy.example'), query('proxy.example.org'), query('proxy.example', 12),
                  query('mobile.hotspot'), query('a.lan'), query('1.0.0.127.in-addr.arpa'), query('1.0.ip6.arpa', 28), query('.')):
            a.send(q)
            request, peer = direct.recvfrom(4096)
            assert request == q
            direct.sendto(answer(q), peer)
            assert a.recv(4096) == answer(q)
        quiet(proxy)

        # TC must reach dnsmasq so that the same query can be retried over TCP.
        q = query('proxy.example')
        a.send(q)
        request, peer = proxy.recvfrom(4096)
        assert request == q
        proxy.sendto(answer(q, truncated=True), peer)
        assert a.recv(4096) == answer(q, truncated=True)


def check_tcp(addr, direct, proxy):
    with connect(addr) as c:
        for name, resolver in [('proxy.example', proxy), ('plain.example', direct),
                               ('www.proxy.example', proxy)]:
            q = query(name)
            data = frame(q)
            c.sendall(data[:1])
            c.sendall(data[1:])
            with resolver.accept()[0] as u:
                u.settimeout(2)
                assert read(u, len(data)) == data
                data = frame(answer(q))
                u.sendall(data[:3])
                u.sendall(data[3:])
                assert read(c, len(data)) == data
        c.sendall(frame(query('proxy.example')))
        with proxy.accept()[0] as u:
            u.sendall(frame(answer(query('different.example'))))
            assert not c.recv(1)
        quiet(direct)

    # Abort a client while the upstream socket is still open.
    with connect(addr) as c:
        c.sendall(frame(query('proxy.example')))
        u, _ = proxy.accept()
    with u:
        u.sendall(frame(answer(query('proxy.example'))))
    with connect(addr) as c:
        c.sendall(b'\xff\xff')
        assert not c.recv(1)


def check_timeouts(addr, direct, proxy):
    with connect(addr) as stream, socket.socket(type=socket.SOCK_DGRAM) as udp:
        q = query('proxy.example')
        stream.sendall(frame(q))
        with proxy[0].accept()[0] as u:
            u.settimeout(2)
            assert read(u, len(frame(q))) == frame(q)
            for _ in range(24):
                udp.sendto(q, addr)
            peers = [proxy[1].recvfrom(4096)[1] for _ in range(24)]
            assert len(set(peers)) == 24
            stream.settimeout(8)
            assert stream.recv(1) == b''
            quiet(*direct)
            for peer in peers:
                proxy[1].sendto(answer(q), peer)
            quiet(udp)
            udp.sendto(q, addr)
            req, peer = proxy[1].recvfrom(4096)
            assert req == q
            proxy[1].sendto(answer(q), peer)
            udp.settimeout(2)
            assert udp.recv(4096) == answer(q)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--binary', default=Path(__file__).resolve().parents[1] / 'build/mifiweb')
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as tmp, ExitStack() as stack:
        index = Path(tmp) / 'domains'
        index.write_bytes(b'a.lan\nin-addr.arpa\nip6.arpa\nmobile.hotspot\nproxy.example\n')
        direct, proxy = endpoints(stack), endpoints(stack)
        with ExitStack() as reserve:
            addr = endpoints(reserve)[0].getsockname()
        cmd = [args.binary, 'gfw-dns', index, HOST, str(addr[1]), str(direct[0].getsockname()[1]),
               str(proxy[0].getsockname()[1])]
        with subprocess.Popen(cmd) as child:
            try:
                deadline = time.monotonic() + 3
                while True:
                    assert child.poll() is None
                    try:
                        connect(addr).close()
                        break
                    except ConnectionRefusedError:
                        assert time.monotonic() < deadline
                        time.sleep(.02)
                # Allow the readiness probe's TCP client to be reaped.
                quiet(*direct, *proxy)
                proc = Path(f'/proc/{child.pid}/fd')
                baseline = len(list(proc.iterdir())) if proc.is_dir() else None
                check_udp(addr, direct[1], proxy[1])
                check_tcp(addr, direct[0], proxy[0])
                check_timeouts(addr, direct, proxy)
                assert child.poll() is None
                quiet(*direct, *proxy)
                if baseline is not None:
                    assert len(list(proc.iterdir())) == baseline, 'DNS file descriptor leak'
            finally:
                child.terminate()
                child.wait(timeout=5)
    print('GFW DNS loopback tests passed (UDP, TCP, mixed routes, invalid packets and timeouts)')


if __name__ == '__main__':
    main()
