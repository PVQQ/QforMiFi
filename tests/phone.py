"""Device-side integration from the CI phone namespace, pinned to the installer."""
import os
import re
import secrets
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
client.login(re.search(rb'QforMiFi Web password [^\n]*: ([a-f0-9]{32})', output.encode())[1])
assert b'model=t9\n' in call('status')
assert call('stats') and call('nodes')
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
