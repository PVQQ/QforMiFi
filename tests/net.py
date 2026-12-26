"""Helpers for network.sh.

net.py serve LOG                   the internet: web, UDP and DNS servers. LOG gets the names looked up.
net.py tcp|udp ADDRESS             print the address a site sees us come from
net.py dns NAME TYPE [SERVER]      print the answer
net.py answer LINK PASSWORD CMD... run a command in a terminal and answer its questions
"""
import os, pty, select, signal, socket, sys, threading, time
from dnslib import A, AAAA, QTYPE, RCODE, RR, DNSError, DNSRecord

HOSTS = {'api.spotify.com.': 83, 'open.spotify.com.': 83, 'direct.test.': 80, 'www.direct.test.': 80,
         'other.test.': 81, 'px.direct.test.': 82}


def server(kind, address, port):
    s = socket.socket(socket.AF_INET6 if ':' in address else socket.AF_INET, kind)
    s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    if ':' in address:
        s.setsockopt(socket.IPPROTO_IPV6, socket.IPV6_V6ONLY, 1)
    s.bind((address, port))
    return s


def serve_tcp(address):
    s = server(socket.SOCK_STREAM, address, 80)
    s.listen(50)
    while True:
        c, peer = s.accept()
        try:
            c.sendall(peer[0].encode())
            c.close()
        except OSError:
            pass


def serve_udp(address):
    s = server(socket.SOCK_DGRAM, address, 443)
    while True:
        _, peer = s.recvfrom(2000)
        s.sendto(peer[0].encode(), peer)


def serve_dns(address, tag, log):
    s = server(socket.SOCK_DGRAM, address, 53)
    while True:
        data, peer = s.recvfrom(2000)
        query = DNSRecord.parse(data)
        name = str(query.q.qname).lower()
        with open(log, 'a') as f:
            f.write(f'{tag} {name}\n')
        reply = query.reply()
        if name not in HOSTS:
            reply.header.rcode = RCODE.NXDOMAIN
        elif query.q.qtype == QTYPE.A:
            reply.add_answer(RR(name, QTYPE.A, rdata=A(f'203.0.113.{HOSTS[name]}'), ttl=5))
        elif query.q.qtype == QTYPE.AAAA:
            reply.add_answer(RR(name, QTYPE.AAAA, rdata=AAAA(f'2001:db8:3::{HOSTS[name]}'), ttl=5))
        s.sendto(reply.pack(), peer)


def probe_reply(data, protocol, peer, log):
    query = DNSRecord.parse(data)
    reply = query.reply()
    name = str(query.q.qname).lower()
    if name == 'one.one.one.one.' and query.q.qtype == QTYPE.A:
        with open(log, 'a') as f:
            f.write(f'{protocol} {peer[0]}\n')
        reply.add_answer(RR(name, QTYPE.A, rdata=A('1.1.1.1'), ttl=5))
    else:
        reply.header.rcode = RCODE.NXDOMAIN
    return reply.pack()


def serve_probe6(kind, log):
    s = server(kind, '2606:4700:4700::1111', 53)
    if kind == socket.SOCK_STREAM:
        s.listen(8)
    while True:
        try:
            if kind == socket.SOCK_DGRAM:
                data, peer = s.recvfrom(2000)
                s.sendto(probe_reply(data, 'udp', peer, log), peer)
            else:
                c, peer = s.accept()
                with c, c.makefile('rb') as stream:
                    c.settimeout(3)
                    size = int.from_bytes(stream.read(2), 'big')
                    data = probe_reply(stream.read(size), 'tcp', peer, log)
                    c.sendall(len(data).to_bytes(2, 'big') + data)
        except (OSError, DNSError):
            # We deliberately break routes and interrupt probes during the tests.
            continue


def serve(log):
    jobs = [(serve_tcp, '0.0.0.0'), (serve_tcp, '::'), (serve_dns, '10.64.0.1', 'carrier', log), (serve_dns, '1.1.1.1', 'remote', log)]
    for kind in socket.SOCK_STREAM, socket.SOCK_DGRAM:
        jobs.append((serve_probe6, kind, log + '.v6'))
    for n in sorted(set(HOSTS.values())):
        jobs += [(serve_udp, f'203.0.113.{n}'), (serve_udp, f'2001:db8:3::{n}')]
    for job, *args in jobs:
        threading.Thread(target=job, args=args).start()


def probe(kind, name, *more):
    if kind == 'tcp':
        s = socket.create_connection((name, 80), 4)
        return s.recv(100).decode() or 'nothing'
    address = name if kind == 'udp' else (more[1:] or ['192.168.0.1'])[0]
    s = socket.socket(socket.AF_INET6 if ':' in address else socket.AF_INET, socket.SOCK_DGRAM)
    s.settimeout(6)
    s.connect((address, 443 if kind == 'udp' else 53))
    if kind == 'udp':
        s.send(b'x')
        return s.recv(100).decode()
    s.send(DNSRecord.question(name, more[0]).pack())
    reply = DNSRecord.parse(s.recv(2000))
    return ' '.join(str(r.rdata) for r in reply.rr) or RCODE[reply.header.rcode]


def answer(link, password, *command):
    pid, fd = pty.fork()
    if pid == 0:
        os.execvp(command[0], command)
    seen, new, answers = b'', b'', {b'\n> ': link, b'(yes/no': 'yes', b'assword:': password}
    end = time.time() + 120
    while time.time() < end:
        if not select.select([fd], [], [], 1)[0]:
            continue
        try:
            data = os.read(fd, 4096)
        except OSError:
            break
        if not data:
            break
        seen, new = seen + data, new + data
        for question, reply in answers.items():
            if question in new:
                os.write(fd, reply.encode() + b'\n')
                new = b''
    else:
        os.kill(pid, signal.SIGKILL)
    print(seen.decode(errors='replace').replace('\r', ''), end='', flush=True)
    sys.exit(os.waitstatus_to_exitcode(os.waitpid(pid, 0)[1]))


command, *args = sys.argv[1:]
if command == 'serve':
    serve(*args)
elif command == 'answer':
    answer(*args)
else:
    try:
        print(probe(command, *args))
    except OSError as e:
        print('failed', type(e).__name__)
