"""Loopback fixtures for tests/xray-network.sh. No connection leaves the lab."""
import ssl
import sys
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

from dnslib import DNSRecord


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        address = self.client_address[0].encode()
        self.send_response(200)
        self.send_header('Content-Length', str(len(address)))
        self.end_headers()
        self.wfile.write(address)

    def log_message(self, *_):
        pass


def https(cert, key):
    # Vision with a real inner TLS session, independent of the REALITY target.
    server = ThreadingHTTPServer(('203.0.113.83', 443), Handler)
    ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    ctx.minimum_version = ssl.TLSVersion.TLSv1_3
    ctx.load_cert_chain(cert, key)
    server.socket = ctx.wrap_socket(server.socket, server_side=True)
    server.serve_forever()


def tunnel():
    # Under QEMU the ARM client takes longer to bind than the native client.
    for tcp in (True, False):
        for attempt in range(50):
            try:
                question = DNSRecord.question('one.one.one.one', 'A')
                reply = DNSRecord.parse(question.send('127.0.0.1', 60055, tcp=tcp, timeout=8))
                if reply.header.id != question.header.id or not reply.rr or str(reply.rr[0].rdata) != '1.1.1.1':
                    raise RuntimeError('unexpected IPv6 tunnel response')
                break
            except ConnectionRefusedError:
                if attempt == 49:
                    raise
                time.sleep(0.1)
    print('TCP and UDP')


if __name__ == '__main__':
    if sys.argv[1] == 'https':
        https(*sys.argv[2:])
    elif sys.argv[1] == 'tunnel':
        tunnel()
    else:
        raise SystemExit('expected https or tunnel')
