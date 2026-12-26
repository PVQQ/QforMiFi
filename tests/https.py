"""Exercise HTTP and HTTPS on the native server with a private loopback-only fake hotspot."""

import argparse
import hashlib
import http.client
import os
import re
import secrets
import shutil
import ssl
import subprocess
import tempfile
import time
from pathlib import Path
from urllib.parse import urlsplit


BINARY = Path(__file__).resolve().parents[1] / 'build/mifiweb'
HOST = '127.0.0.1'
API = r"""#!/bin/sh
set -eu
case "$1" in
    status) printf 'model=t9\nversion=v1.4.2\nengine=sslocal\nrunning=1\nrss=8192\nserver=192.0.2.1:443\nlan=br0\nboot=sysv\nclient=1\nfirewall=1\nipv6=auto\nactive6=block\ndefault=direct\n' ;;
    stats) printf 'rxRate=100\ntxRate=0\nmonth=unknown\nclient=192.168.0.2\t02:11:22:33:44:55\tphone\n' ;;
    nodes) printf 'auto\t1\n1\t新节点\tss\t1\n2\tSecond\txray\t0\n' ;;
    rules) cat rules ;;
    save) cat >run/saved ;;
    update) : >run/updated ;;
    auto) cat >run/auto ;;
    restart)
        : >run/started
        for n in 1 2 3 4 5 6 7 8 9 10; do
            if test -f run/release; then : >run/restarted; exit 0; fi
            sleep 1
        done
        exit 1 ;;
    start) exit 8 ;;
    backup) cat snapshot ;;
    restore) cat >run/restored ;;
    *) exit 2 ;;
esac
"""


def wait_for(check):
    deadline = time.monotonic() + 12
    while not check():
        if time.monotonic() >= deadline:
            raise AssertionError('timed out waiting for ' + check.__name__)
        time.sleep(0.05)


def rules(proxy):
    direct = b'mobile.hotspot\nhotspot.webui\n'
    return b'a' * 32 + f' direct auto {len(proxy)} {len(direct)}\n'.encode() + proxy + direct


class Client:
    token = 'login'

    def __init__(self, url, fingerprint):
        self.origin = url.rstrip('/')
        self.port = urlsplit(url).port
        self.context = None
        if fingerprint is None:
            assert 8080 <= self.port <= 8089 and url == f'http://{HOST}:{self.port}/'
            return
        assert 8443 <= self.port <= 8452 and url == f'https://{HOST}:{self.port}/'
        cert = ssl.get_server_certificate((HOST, self.port), timeout=5)
        digest = hashlib.sha256(ssl.PEM_cert_to_DER_cert(cert)).digest()
        assert fingerprint == digest.hex(':').upper()
        self.context = ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT)
        self.context.load_verify_locations(cadata=cert)

    def request(self, name, body=b'', expected=200, headers=None, disconnect=False):
        static = name.startswith('/')
        fields = {} if static else {
            'Origin': self.origin, 'Content-Type': 'application/octet-stream',
            'X-QforMiFi-Token': self.token,
        }
        for key, value in (headers or {}).items():
            if value is None:
                fields.pop(key)
            else:
                fields[key] = value
        conn = (http.client.HTTPSConnection(HOST, self.port, context=self.context, timeout=15)
                if self.context else http.client.HTTPConnection(HOST, self.port, timeout=15))
        try:
            conn.request('GET' if static else 'POST', name if static else '/ctl/' + name,
                         body, fields)
            if disconnect:
                return
            res = conn.getresponse()
            assert res.status == expected, f'{name} returned HTTP {res.status}, expected {expected}'
            assert res.getheader('Cache-Control') == 'no-store'
            assert res.getheader('X-Frame-Options') == 'DENY'
            assert "default-src 'none'" in res.getheader('Content-Security-Policy')
            data = res.read()
            assert len(data) == int(res.getheader('Content-Length'))
            return data
        finally:
            conn.close()

    def login(self, password):
        token = self.request('login', password)
        assert re.fullmatch(b'[0-9a-f]{64}', token)
        self.token = token.decode()

    def job(self):
        return dict(line.split('=', 1) for line in self.request('job').decode().splitlines())

    def finished(self, number, action, error=''):
        wait_for(lambda: self.job()['state'] != 'running')
        assert self.job() == dict(id=number, action=action, error=error,
                                  state='failed' if error else 'done')


def exercise(client, run, password, snapshot):
    call = client.request
    home = call('/')
    assert b'data-hotspot' in home and b'<style>' in home and home.count(b'<script>') == 2
    assert b'<script src' not in home and b'rel="stylesheet"' not in home
    for path in ('/app.js', '/style.css', '/device.js'):
        assert not call(path, expected=404)
    assert not call('/.web.auth', expected=404)
    call('/', headers={'Host': 'localhost'}, expected=400)
    call('status', expected=403)
    call('t9info', expected=403)
    call('t9imei', expected=403)
    call('save', b'ignored', 403)
    assert not (run / 'saved').exists()
    client.login(password)
    other = ('http://' if client.context else 'https://') + urlsplit(client.origin).netloc
    call('status', headers={'Origin': other}, expected=400)
    for headers in ({'Host': 'localhost'}, {'Origin': 'https://localhost'}, {'Origin': None},
                    {'Content-Type': 'text/plain'}, {'X-QforMiFi-Token': None}):
        call('status', headers=headers, expected=400)
    assert b'model=t9\n' in call('status')
    # Missing model, arbitrary arguments and unknown actions must all fail closed.
    assert call('t9info', expected=502) == b'unavailable'
    assert call('t9imei', expected=502) == b'unavailable'
    call('t9imei', b'anything\n', 400)
    call('t9imei', headers={'Origin': other}, expected=400)
    call('t9info', b'anything\n', 400)
    call('t9set', expected=400)
    call('auto', b'1\n')
    call('auto', b'0\r', 400)
    assert (run / 'auto').read_bytes() == b'1\n'
    assert client.job()['state'] == 'idle'
    frame = rules(b'example.org\n')
    client.finished(call('save', frame, 202).decode(), 'save')
    assert (run / 'saved').read_bytes() == frame
    client.finished(call('start', expected=202).decode(), 'start', 'recovery')

    # A phone can lose Wi-Fi as soon as a restart begins. Drop the TLS
    # connection without reading any response and wait for the job independently.
    call('restart', disconnect=True)
    wait_for((run / 'started').exists)
    job = client.job()
    assert job['state'] == 'running' and job['action'] == 'restart'
    assert call('stop', expected=409) == b'busy'
    (run / 'release').touch()
    client.finished(job['id'], 'restart')
    assert (run / 'restarted').exists()

    phrase = secrets.token_bytes(16).hex().encode() + b'\n'
    call('backup', b'short\n', 400)
    archive = call('backup', phrase)
    assert archive.startswith(b'QMF1') and len(archive) == len(snapshot) + 48
    assert snapshot not in archive and call('backup', phrase) != archive
    call('restore', b'wrong-passphrase\n' + archive, 400)
    assert not (run / 'restored').exists()
    client.finished(call('restore', phrase + archive, 202).decode(), 'restore')
    assert (run / 'restored').read_bytes() == snapshot
    assert not list(run.glob('.private.*'))

    call('logout')
    call('t9info', expected=403)
    call('t9imei', expected=403)
    call('status', expected=403)
    client.login(password)
    changed = secrets.token_hex(16).encode()
    call('password', b'wrong-password\n' + changed, 403)
    for invalid in (b'', b'x' * 129, b'x\ny'):
        call('password', password + b'\n' + invalid, 400)
    for short in (b'7', ' 密! '.encode()):
        call('password', password + b'\n' + short)
        call('status', expected=403)
        call('login', password, 403)
        client.login(short)
        password = short
    call('password', password + b'\n' + changed)
    call('status', expected=403)
    call('login', password, 403)
    client.login(changed)
    call('logout')
    return changed


def browser_test(origin, password, run):
    from playwright.sync_api import expect, sync_playwright

    chrome = os.environ.get('CHROME_BIN') or shutil.which('google-chrome') or shutil.which('chromium')
    with sync_playwright() as playwright, playwright.chromium.launch(executable_path=chrome) as browser:
        # Also exercise the actual embedded page with its real CSP and TLS
        # responses. Only the shell backend is a fixture for this login.
        mobile = browser.new_page(ignore_https_errors=True, viewport={'width': 360, 'height': 760})
        errors = []
        mobile.on('pageerror', lambda e: errors.append(str(e)))
        requests = []
        mobile.on('request', lambda req: requests.append(req.url))
        mobile.clock.install()
        mobile.goto(origin + '/')
        assert not any(url.endswith(('.js', '.css')) for url in requests)
        assert mobile.locator('.logo').evaluate("el => el.getBoundingClientRect().width <= 40")
        assert mobile.evaluate("getComputedStyle(document.body).margin === '0px'")
        assert mobile.evaluate("Array.from(document.querySelectorAll('svg')).every(el => el.hasAttribute('width') && el.hasAttribute('height'))")
        assert 'admin' in mobile.locator('[data-t="loginTip"]').text_content()
        if origin.startswith('http:'):
            assert 'unencrypted' in mobile.locator('[data-t="loginTip"]').text_content()
        mobile.locator('#password').fill(password.decode())
        mobile.locator('#login button').click()
        mobile.locator('#home').wait_for(state='visible', timeout=12000)
        assert mobile.locator('#model').text_content() == 'Franklin T9'
        assert mobile.locator('#version').text_content() == 'v1.4.2'
        mobile.locator('#update').click()
        assert not (run / 'updated').exists()
        mobile.locator('#proceed').click()
        expect(mobile.locator('#notice')).to_contain_text('Update installed', timeout=12000)
        assert (run / 'updated').is_file()
        # Use the real embedded page, credentials and transport on both schemes.
        # The local About reader is exercised separately against the mock modem.
        reads = []

        def about(route):
            req = route.request
            assert req.method == 'POST' and not req.post_data_buffer
            assert req.headers.get('origin') == origin
            assert re.fullmatch('[a-f0-9]{64}', req.headers['x-qformifi-token'])
            action = req.url.rsplit('/', 1)[1]
            reads.append(action)
            field = 'imei=000000000001234' if action == 't9imei' else 'last4=1234'
            route.fulfill(body=field + '\nsoftware=R717F21.FR.1311\n')

        for action in ('t9info', 't9imei'):
            mobile.route(origin + '/ctl/' + action, about)
        mobile.locator('[data-tab="tools"]').click()
        mobile.locator('#imeiHelp summary').click()
        expect(mobile.locator('#plainT9')).to_be_visible(visible=origin.startswith('http:'))
        assert not reads
        mobile.locator('[data-action="t9info"]').click()
        box, full = mobile.locator('#about'), mobile.locator('#full')
        expect(box).to_contain_text('•••• 1234')
        assert reads == ['t9info'] and '000000000001234' not in mobile.content()
        full.click()
        expect(box).to_contain_text('000000000001234')
        expect(full).to_have_text('Hide')
        full.click()
        expect(box).to_contain_text('•••• 1234')
        full.click()
        expect(box).to_contain_text('000000000001234')
        mobile.clock.fast_forward(21000)
        expect(box).to_contain_text('•••• 1234')
        assert reads == ['t9info', 't9imei', 't9imei']
        assert '000000000001234' not in mobile.content()
        full.click()
        expect(box).to_contain_text('000000000001234')
        mobile.locator('#logout').click()
        expect(box).to_be_empty()
        mobile.locator('#login').wait_for(state='visible')
        assert not errors, errors
        mobile.close()
        page = browser.new_page(ignore_https_errors=True)
        # A separate anonymous page exercises the adapter directly.
        page.goto(origin + '/')
        page.evaluate(r"""async password => {
          const request = window.hotspot.request
          await request('login', {password})
          const status = await request('status'), stats = await request('stats')
          const nodes = await request('nodes'), rules = await request('rules')
          if (status.model !== 't9' || !status.running || status.memory !== 8) throw Error('status')
          if (stats.rxRate !== 100 || stats.month !== null || stats.txRate !== 0 ||
              stats.clients[0].name !== 'phone') throw Error('stats')
          if (!nodes.auto || !nodes.nodes[0].active || nodes.nodes[0].name !== '新节点' ||
              nodes.nodes[1].engine !== 'xray') throw Error('nodes')
          if (rules.proxy !== '# 测试\n' || rules.ipv6 !== 'auto') throw Error('rules')
          await request('save', {...rules, proxy: '# 新规则\nexample.org\n'})
          await request('logout')
          if (sessionStorage.getItem('mifi-session')) throw Error('logout')
        }""", password.decode())
        assert (run / 'saved').read_bytes() == rules('# 新规则\nexample.org\n'.encode())


def t9_test():
    """Exercise the actual factory reader with a loopback-only fixture."""
    import json
    from http.server import BaseHTTPRequestHandler, HTTPServer
    from threading import Thread

    class About(BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass

        def do_POST(self):
            assert self.path == '/cgi-bin/about.index.cgi'
            assert not self.headers.get('Cookie') and not self.headers.get('Authorization')
            assert json.loads(self.rfile.read(int(self.headers['Content-Length']))) == {
                'command': 'load', 'params': 'null'}
            self.send_response(self.server.status)
            self.send_header('Content-Length', str(len(self.server.reply)))
            self.end_headers()
            self.wfile.write(self.server.reply)

    harness = r"""
#include "t9.c"
int main(int argc, char **argv) {
    struct in_addr ip;
    if (inet_pton(AF_INET,"127.0.0.2",&ip)!=1) return 1;
    if (argc==1) return t9_about(ip,false);
    return fetch_about(ip,atoi(argv[1]),argc>2);
}
"""
    with tempfile.TemporaryDirectory() as tmp, HTTPServer(('127.0.0.2', 0), About) as server:
        reader = Path(tmp) / 'reader'
        subprocess.run(['cc', '-std=gnu11', '-Wall', '-Wextra', '-Werror', '-I',
                        BINARY.parents[1] / 'device', '-x', 'c', '-', '-o', reader],
                       input=harness.encode(), check=True)
        (Path(tmp) / 'model').write_text('t10\n')
        assert subprocess.run([reader], cwd=tmp, timeout=5).returncode == 7
        (Path(tmp) / 'model').write_text('t9\n')
        Thread(target=server.serve_forever, daemon=True).start()

        def check(data, want=b'', full=False, status=200):
            server.status = status
            server.reply = data if isinstance(data, bytes) else json.dumps(data).encode()
            run = subprocess.run([reader, str(server.server_port)] + (['full'] if full else []),
                                 cwd=tmp, capture_output=True, timeout=5)
            assert run.returncode == (0 if want else 7), run.returncode
            assert run.stdout == want and not run.stderr

        record = dict(model='Franklin R717', software_version='R717F21.FR.1311',
                      firmware_version='R717F21.FR.M1311', web_app_version='R717F21.FR.A1311',
                      imei='000000000001234', imsi='not-for-output', wifi_password='"imei":"xyz"',
                      irrelevant=[{'imei': '000000000000009'}, True, None, 1.25])
        versions = b'software=R717F21.FR.1311\nfirmware=R717F21.FR.M1311\nweb=R717F21.FR.A1311\n'
        check(dict(result='S_OK', data=record), b'last4=1234\n' + versions)
        check(record, b'imei=000000000001234\n' + versions, full=True)
        check(dict(record, imei=100000000001234), b'last4=1234\n' + versions)
        check(dict(record, model='RT410'))
        check(dict(result='LOGIN_REQUIRED', data=record))
        nested = dict(imei=record['imei'])
        check(dict(software_version=record['software_version'], data=nested))
        check(dict(data=nested, software_version=record['software_version']))
        check(dict(record, imei='000000000001234,abc'))
        check(dict(record, imei='000000000001234\nsecret'))
        check(dict(record, imei='000000000000000'))
        check(dict(imei=record['imei'], software_version='RT410F21.FR.1311'))
        check(dict(imei=record['imei'], software_version='R717F21.FR.1311\nsecret'))
        check(record, status=302)
        check(record, status=403)
        check(b'{"imei":"000000000001234",' + json.dumps(record).encode()[1:])
        check(json.dumps(record).encode()[:-1])
        check(b'<html>Login</html>')
        check(b' ' * 32768)
        server.shutdown()


def release_roots_test():
    """Check the old-firmware retry path against signed TLS release downloads."""
    script = (BINARY.parents[1] / 'install.sh').read_text().split('\nmain "$@"')[0]
    with tempfile.TemporaryDirectory() as folder:
        base = Path(folder)
        (base / 'functions').write_text(script)
        pem = subprocess.check_output(['sh', '-c', '. ./functions; update_roots'], cwd=base)
        ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT)
        ctx.load_verify_locations(cadata=pem.decode('ascii'))
        assert ctx.cert_store_stats()['x509_ca'] >= 10
        if not os.environ.get('GITHUB_ACTIONS'):
            return
        # Simulate a missing trust store on the first request. Only the roots
        # embedded in the installer may authenticate the redirected download.
        for name in ('wget', 'curl'):
            path = base / name
            path.mkdir()
            for cmd in (name, 'grep', 'cat'):
                (path / cmd).symlink_to(shutil.which(cmd))
            program = r"""
. ./functions
tmp=$PWD
url=https://github.com/PVQQ/QforMiFi/releases/download/v1.4.1
PATH=$PWD/$1
wget() {
    case "$1" in
        --help) command wget --help ;;
        --ca-certificate=*) command wget --ca-directory="$tmp" --timeout=20 --tries=2 "$@" ;;
        *) printf 'partial'; return 5 ;;
    esac
}
curl() {
    case " $* " in
        *' --cacert '*) command curl --capath "$tmp" --max-time 40 --retry 2 "$@" ;;
        *) printf 'partial'; return 60 ;;
    esac
}
if [ "$1" = wget ]; then unset -f curl; fi
fetch SHA256SUMS sums
"""
            subprocess.run(['sh', '-c', program, 'test', name], cwd=base, check=True, timeout=100)
            assert hashlib.sha256((base / 'sums').read_bytes()).hexdigest() == (
                '3d978c3ce1f7c408abccdc9b3292a20cf8cb2da954dbc5d7abeee818fcd50754')


def main():
    release_roots_test()
    t9_test()
    parser = argparse.ArgumentParser()
    parser.add_argument('--browser', action='store_true')
    args = parser.parse_args()
    for plaintext in (False, True):
        exercise_mode(args, plaintext)


def exercise_mode(args, plaintext):
    with tempfile.TemporaryDirectory() as directory:
        base = Path(directory).resolve()
        run = base / 'run'
        run.mkdir(mode=0o700)
        (base / 'web-api.sh').write_text(API)
        (base / 'rules').write_bytes(rules('# 测试\n'.encode()))
        snapshot = bytes(range(256)) * 160
        (base / 'snapshot').write_bytes(snapshot)
        password = subprocess.check_output([BINARY, 'reset'], cwd=base, timeout=10).split()[-1]
        assert password == b'admin'
        identity = subprocess.check_output([BINARY, 'identity', HOST], cwd=base, timeout=10)
        assert subprocess.check_output([BINARY, 'identity', HOST], cwd=base, timeout=10) == identity
        assert all(p.stat().st_mode & 0o077 == 0 for p in base.glob('.web.*'))
        if plaintext:
            (base / '.web.http').touch(mode=0o600)
            (base / '.web.identity').unlink()
        proc = subprocess.Popen([BINARY, 'serve', HOST, 'lo', run], cwd=base)
        try:
            url = run / 'web.url'
            wait_for(lambda: proc.poll() is not None or (url.exists() and url.stat().st_size))
            assert proc.poll() is None, 'HTTPS server exited before startup'
            client = Client(url.read_text().strip(), None if plaintext else identity.decode().split()[-1])
            changed = exercise(client, run, password, snapshot)
            if args.browser:
                browser_test(client.origin, changed, run)
            for _ in range(4):
                assert client.request('login', password, 403) == b'auth'
            assert client.request('login', password, 429) == b'rate'
            assert client.request('login', changed, 429) == b'rate'
        finally:
            (run / 'release').touch()
            proc.terminate()
            try:
                proc.wait(timeout=10)
            except subprocess.TimeoutExpired:
                proc.kill()
                proc.wait()
                raise
        assert proc.returncode == 0 and not url.exists()
    print(('Native HTTP tests passed' if plaintext else 'Native HTTPS tests passed') + (' with Chrome' if args.browser else ''))


if __name__ == '__main__':
    main()
