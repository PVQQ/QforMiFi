"""Device-side integration from the CI phone namespace, pinned to the installer."""
import http.client
import os
import re
import secrets
import socket
import sys
import time
from pathlib import Path
import https

https.HOST = '192.168.0.1'
output = Path(sys.argv[1]).read_text()
url = re.search(r'QforMiFi Web: (https://[^\s]+/)', output)[1]
pin = re.search(r'Certificate SHA-256: ([0-9A-F:]+)', output)[1]
client = https.Client(url, pin)
call = client.request
assert b'<html data-hotspot' in call('/')
call('status', expected=403)
call('node', b'1\n', 403)
client.login(re.search(rb'QforMiFi Web password [^\n]*: (admin)', output.encode())[1])
status = call('status')
assert b'model=t9\n' in status and b'serverName=Original\n' in status
assert call('stats') and call('nodes')
original = os.environ['TEST_NODE'].split('#')[0].encode()
assert call('node', b'1\n') == original + b'\n'
assert original not in call('nodes') + status
endpoint = original.rsplit(b'@', 1)[1]
assert b'server=' + endpoint + b'\n' in status
call('put', '1\t西雅图=1\t\n'.encode())
assert 'serverName=西雅图=1\n'.encode() in call('status')
for invalid in (b'0\n', b'01\n', b'13\n', b'1\n2\n'):
    call('node', invalid, 400)
call('node', b'12\n', 409)
# A bad Origin is rejected before the server reads the body. Send the valid ID
# with the headers in one TLS record to avoid a reset from unread pending data.
with socket.create_connection((https.HOST, client.port), timeout=10) as sock:
    with client.context.wrap_socket(sock, server_hostname=https.HOST) as tls:
        tls.sendall(('POST /ctl/node HTTP/1.1\r\n'
                     f'Host: {https.HOST}:{client.port}\r\n'
                     'Origin: https://unrelated.example\r\n'
                     f'X-QforMiFi-Token: {client.token}\r\n'
                     'Content-Type: application/octet-stream\r\n'
                     'Content-Length: 2\r\n\r\n1\n').encode())
        with http.client.HTTPResponse(tls) as response:
            response.begin()
            assert response.status == 400 and response.read() == b'invalid'
            assert response.getheader('Cache-Control') == 'no-store'
# Editing the active saved entry changes only the library until Use.
edited = original.rsplit(b':', 1)[0] + b':8443'
call('put', b'1\tEdited\t' + edited + b'\n')
assert call('node', b'1\n') == edited + b'\n'
assert b'Edited\tss\t0\n' in call('nodes')
status = call('status')
assert b'serverName=\n' in status and b'server=' + endpoint + b'\n' in status
call('put', b'1\tOriginal\t' + original + b'\n')
assert b'Original\tss\t1\n' in call('nodes')
phrase = secrets.token_hex(16).encode() + b'\n'
backup = call('backup', phrase)
assert backup.startswith(b'QMF1')


def run(name, body=b''):
    expected = call(name, body, 202).decode()
    end = time.monotonic() + 65
    while time.monotonic() < end:
        job = client.job()
        if job['state'] != 'running':
            assert job['id'] == expected and job['state'] == 'done', job
            return
        time.sleep(0.5)
    raise AssertionError(name + ' timed out')


run('stop')
assert b'running=0\n' in call('status')
run('restore', phrase + backup)
assert b'running=0\n' in call('status')
run('switch', os.environ['TEST_NODE'].encode() + b'\n')
assert b'running=1\n' in call('status')
call('logout')
call('node', b'1\n', 403)
