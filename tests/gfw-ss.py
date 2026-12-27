"""Unprivileged loopback integration with shadowsocks-rust v1.25.0.

Install native sslocal and ssserver in build/ as in tests/network.sh. SOCKS
requests carry numeric addresses, so the DNS reverse mapping in sslocal is
the only way a name can affect a subsequent connection. Optionally pass
--index with a compiled plaintext list containing spotify.com to test the
entire snapshot. The resolvers and all destinations remain on loopback.
"""
import argparse
from contextlib import ExitStack
from ipaddress import ip_address
import json
from pathlib import Path
import secrets
import shutil
from select import select
import socket
import socketserver
import struct
import subprocess
import tempfile
import threading
import time


HOST = '127.0.0.1'
EGRESS = '127.0.0.2'
MATCHED = '127.0.0.10'
PLAIN = '127.0.0.11'


class Resolver(socketserver.BaseRequestHandler):
    def handle(self):
        packet, sock = self.request
        end = packet.index(b'\0', 12)
        name = []
        i = 12
        while i < end:
            name.append(packet[i+1:i+1+packet[i]].decode('ascii').lower())
            i += 1 + packet[i]
        typ = struct.unpack('!H', packet[end+1:end+3])[0]
        self.server.seen.append(('.'.join(name), typ, self.client_address[0]))
        ip = ip_address(self.server.ip if typ == 1 else '::1').packed
        reply = (packet[:2] + struct.pack('!5H', 0x8180, 1, 1, 0, 0) + packet[12:end+5]
                 + struct.pack('!HHHIH', 0xc00c, typ, 1, 30, len(ip)) + ip)
        sock.sendto(reply, self.client_address)


def resolver(stack, ip):
    server = stack.enter_context(socketserver.UDPServer((HOST, 0), Resolver))
    server.ip = ip
    server.seen = []
    threading.Thread(target=server.serve_forever, args=(.05,), daemon=True).start()
    stack.callback(server.shutdown)
    return server


def ports(n):
    with ExitStack() as stack:
        selected = []
        while len(selected) < n:
            sock = stack.enter_context(socket.socket())
            sock.bind((HOST, 0))
            udp = stack.enter_context(socket.socket(type=socket.SOCK_DGRAM))
            try:
                udp.bind(sock.getsockname())
            except OSError:
                continue
            selected.append(sock.getsockname()[1])
        return selected


def launch(stack, port, *cmd):
    p = stack.enter_context(subprocess.Popen([str(x) for x in cmd], stdout=subprocess.DEVNULL))
    stack.callback(p.terminate)
    deadline = time.monotonic() + 5
    while True:
        assert p.poll() is None, cmd[0]
        try:
            socket.create_connection((HOST, port), timeout=1).close()
            return p
        except ConnectionRefusedError:
            assert time.monotonic() < deadline, cmd[0]
            time.sleep(.02)


def lookup(port, name, address):
    ip = ip_address(address)
    data = (struct.pack('!6H', 9001, 256, 1, 0, 0, 0) +
            b''.join(bytes([len(x)]) + x.encode() for x in name.split('.')) +
            struct.pack('!BHH', 0, 1 if ip.version == 4 else 28, 1))
    with socket.socket(type=socket.SOCK_DGRAM) as s:
        s.settimeout(5)
        s.connect((HOST, port))
        s.send(data)
        reply = s.recv(4096)
        assert reply[:2] == data[:2] and reply.endswith(ip.packed), reply


def probe(port, address, expected_peer):
    ip = ip_address(address)
    # Observe the actual source address of the outbound connection. IPv6 has
    # only one loopback address, so also verify the path by stopping ssserver.
    with socket.socket(socket.AF_INET6 if ip.version == 6 else socket.AF_INET) as target:
        target.bind((address, 0))
        target.settimeout(3)
        target.listen(1)
        with socket.create_connection((HOST, port), timeout=3) as s:
            s.sendall(b'\5\1\0')
            assert s.recv(2, socket.MSG_WAITALL) == b'\5\0'
            request = bytes([5, 1, 0, 1 if ip.version == 4 else 4]) + ip.packed
            s.sendall(request + struct.pack('!H', target.getsockname()[1]))
            reply = s.recv(4, socket.MSG_WAITALL)
            if reply[:2] == b'\5\0':
                s.recv(6 if reply[3] == 1 else 18, socket.MSG_WAITALL)
                s.sendall(b'ping')
            if expected_peer is None:
                assert not select([target], [], [], .2)[0], 'failed proxy fell back to direct'
                return
            assert reply[:2] == b'\5\0', reply
            c, peer = target.accept()
            with c:
                c.settimeout(3)
                assert c.recv(4, socket.MSG_WAITALL) == b'ping'
                assert peer[0] == expected_peer, (address, peer, expected_peer)
                c.sendall(b'pong')
                assert s.recv(4, socket.MSG_WAITALL) == b'pong'


def probe_udp(port, address, expected_peer):
    with socket.socket(type=socket.SOCK_DGRAM) as target, socket.socket(type=socket.SOCK_DGRAM) as s:
        target.bind((address, 0))
        target.settimeout(3)
        s.settimeout(3)
        with socket.create_connection((HOST, port), timeout=3) as control:
            control.sendall(b'\5\1\0')
            assert control.recv(2, socket.MSG_WAITALL) == b'\5\0'
            control.sendall(b'\5\3\0\1' + bytes(6))
            reply = control.recv(10, socket.MSG_WAITALL)
            assert reply[:4] == b'\5\0\0\1'
            dst = (socket.inet_ntoa(reply[4:8]), int.from_bytes(reply[8:10], 'big'))
            header = b'\0\0\0\1' + ip_address(address).packed + struct.pack('!H', target.getsockname()[1])
            s.sendto(header + b'ping', dst)
            data, peer = target.recvfrom(256)
            assert data == b'ping' and peer[0] == expected_peer, (data, peer, expected_peer)
            target.sendto(b'pong', peer)
            assert s.recv(256) == header + b'pong'


def local_config(tmp, common, socks, dns_port, resolver_port):
    # Exercise the installed config generator. Retain its ACL, SS DNS policy,
    # and engine options. Replace TPROXY with the unprivileged SOCKS test port.
    src = Path(__file__).resolve().parents[1] / 'qformifi'
    shutil.copy(src / 'gfw.sh', tmp)
    script, marker, _ = (src / 'qformifi').read_text().partition('# ---------- firewall ----------')
    assert marker
    (tmp / 'proxy.txt').write_text('# qfm gfw direct\n#|custom.example\n')
    (tmp / 'direct.txt').write_text('mobile.hotspot\nhotspot.webui\n')
    settings = dict(SERVER=HOST, PORT=common['server_port'], PASSWORD=common['password'],
                    METHOD=common['method'], DNS=HOST, DEFAULT='direct', IPV6='block', LAN='lo')
    (tmp / 'settings.conf').write_text(''.join(f"{k}='{v}'\n" for k, v in settings.items()))
    subprocess.run(['sh'], input=script + '\nbase=$PWD run=$PWD\nload\ncheck_lists\nwrite_config 127.0.0.1\n',
                   text=True, cwd=tmp, check=True)
    lines = (tmp / 'dnsmasq.conf').read_text().splitlines()
    assert [v for v in lines if v.startswith('server=')] == ['server=127.0.0.1#60056']
    local = tmp / 'config.json'
    cfg = json.loads(local.read_text())
    dns = cfg['locals'][-1]
    assert dns['protocol'] == 'dns' and dns['local_address'] == HOST
    assert dns['local_dns_address'] == HOST and dns['local_dns_port'] == 1
    assert dns['remote_dns_address'] == HOST
    dns.update(local_port=dns_port, remote_dns_port=resolver_port)
    cfg['locals'] = [dict(protocol='socks', local_address=HOST, local_port=socks), dns]
    local.write_text(json.dumps(cfg))
    return local


def exercise(tmp, stack, build, index):
    direct, remote = resolver(stack, PLAIN), resolver(stack, MATCHED)
    server, socks, ss_dns, relay = ports(4)
    common = dict(server=HOST, server_port=server, password=secrets.token_hex(16),
                  method='chacha20-ietf-poly1305', mode='tcp_and_udp', runtime={'mode': 'single_thread'})
    conf = tmp / 'server.json'
    conf.write_text(json.dumps(common))
    if index is None:
        index = tmp / 'domains'
        index.write_bytes(b'spotify.com\n')
    local = local_config(tmp, common, socks, ss_dns, remote.server_address[1])
    ss = launch(stack, server, build / 'ssserver', '-c', conf, '-b', EGRESS)
    launch(stack, ss_dns, build / 'sslocal', '-c', local)
    launch(stack, relay, build / 'mifiweb', 'gfw-dns', index, HOST, relay, direct.server_address[1], ss_dns)

    probe(socks, MATCHED, HOST)
    probe(socks, '::1', '::1')
    lookup(relay, 'a.spotify.com', MATCHED)
    lookup(relay, 'spotify.com', '::1')
    lookup(relay, 'notspotify.com', PLAIN)
    assert direct.seen == [('notspotify.com', 1, HOST)], direct.seen
    assert remote.seen == [('a.spotify.com', 1, EGRESS), ('spotify.com', 28, EGRESS)], remote.seen
    probe(socks, MATCHED, EGRESS)
    probe_udp(socks, MATCHED, EGRESS)
    probe_udp(socks, PLAIN, HOST)
    probe(socks, PLAIN, HOST)

    # Remove the IPv4-only source bind before testing IPv6. Keep sslocal
    # running throughout so it keeps its original A and AAAA decisions.
    ss.terminate()
    ss.wait(timeout=5)
    ss = launch(stack, server, build / 'ssserver', '-c', conf)
    probe(socks, '::1', '::1')
    ss.terminate()
    ss.wait(timeout=5)
    probe(socks, MATCHED, None)
    probe(socks, '::1', None)
    probe(socks, PLAIN, HOST)


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--build', type=Path, default=Path(__file__).resolve().parents[1] / 'build')
    parser.add_argument('--index', type=Path)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as tmp, ExitStack() as stack:
        exercise(Path(tmp), stack, args.build, args.index)
    print('GFW Shadowsocks DNS, TCP/UDP, A/AAAA routing and remote outage checks passed')
