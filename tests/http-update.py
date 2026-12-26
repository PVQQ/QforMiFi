"""Exercise a real HTTP update from the phone on the isolated hotspot network."""
import http.client
import os
import secrets
import sys
import time
from pathlib import Path

import https

https.HOST = '192.168.0.1'
run = Path(sys.argv[1])
url = (run / 'web.url').read_text().strip()
client = https.Client(url, None)
client.login(b'admin')
call = client.request
password = secrets.token_hex(12).encode()
call('password', b'admin\n' + password)
client.login(password)
assert b'version=v1.4.2\n' in call('status')
nodes, rules = call('nodes'), call('rules')
# The old dashboard cannot read individual links. Compare with the original
# installation fixture only after the new service has restarted.
link = os.environ['TEST_NODE'].split('#')[0].encode() + b'\n'
assert link.startswith(b'ss://') and link.strip() not in nodes
job_id = call('update', expected=202).decode()
deadline = time.monotonic() + 120
while time.monotonic() < deadline:
    job = client.job()
    if job['state'] != 'running':
        assert job == dict(id=job_id, action='update', state='done', error=''), job
        break
    time.sleep(0.5)
else:
    raise AssertionError('Update timed out')

# Simulate a changed manager binary and wait for its deferred restart.
deadline = time.monotonic() + 40
while time.monotonic() < deadline:
    if (run / 'web.sum').read_text().strip() != 'previous':
        try:
            call('status', expected=403)
            break
        except (OSError, http.client.HTTPException):
            pass
    time.sleep(0.5)
else:
    raise AssertionError('Web manager did not resume on its old HTTP address')
client.login(password)
status = call('status')
assert b'model=t9\n' in status and b'running=1\n' in status
assert f'version={sys.argv[2]}\n'.encode() in status
assert b'serverName=Original\n' in status and b'server=' + link.rsplit(b'@', 1)[1] in status
assert call('nodes') == nodes and call('rules') == rules
assert call('node', b'1\n') == link
call('logout')
call('node', b'1\n', 403)
