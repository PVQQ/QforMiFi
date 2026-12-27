#!/usr/bin/env python3
"""Launch the private, computer-side QforMiFi manager. Python 3.9+, OpenSSH."""
import argparse
import contextlib
import hmac
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
import re
import secrets
import subprocess
import tempfile
import threading
import time

ROOT = Path(__file__).resolve().parent
CLI = '/data/qformifi/qformifi'
MODELS = ('t9', 't10', 'a10', 'linkzone2', 'tmohs1', 'turbo2')
GATEWAYS = {'a10': 'mobile.hotspot', 'turbo2': 'hotspot.webui'}
ASSETS = {'/device.js': ('device.js', 'text/javascript'), '/': ('index.html', 'text/html'), '/app.js': ('app.js', 'text/javascript'),
          '/style.css': ('style.css', 'text/css')}
FIELDS = {'proxy', 'direct', 'default', 'ipv6', 'revision'}
ACTIONS = {'status', 'rules', 'start', 'stop', 'restart', 'switch', 'update', 'save', 'gfw'}
STATUS = {'invalid': 400, 'auth': 403, 'busy': 409, 'conflict': 409,
          'version': 409, 'unavailable': 409}


def asset_bytes(name):
    """Send the same compact scripts from the laptop and the embedded manager."""
    data = (ROOT / 'web' / name).read_bytes()
    # Preserve line endings and avoid altering any multiline string.
    if name.endswith('.js') and b'`' not in data and not re.search(rb'\\\r?\n', data):
        data = re.sub(rb'(?m)^ *(?://[^\n]*)?', b'', data)
        # Retain quoted text verbatim. Skip lines that may contain regular
        # expressions, and keep statement boundaries for semicolon insertion.
        compact = re.compile(rb"""('(?:\\.|[^'\\])*'|"(?:\\.|[^"\\])*")| *(=>|&&|\|\||[=,:;{}()]) *""")
        data = b'\n'.join(line if b'/' in line else compact.sub(lambda m: m[1] or m[2], line)
                          for line in data.split(b'\n') if line)
    if name == 'style.css':
        # Leave spaces in selectors and calc() expressions intact.
        data = re.sub(rb'\s*([{};,])\s*', rb'\1', data)
        data = re.sub(rb':\s+', b':', data).replace(b';}', b'}')
    return data


class Problem(Exception):
    """Only fixed error identifiers are passed to the browser."""


def require(condition, code='invalid'):
    if not condition:
        raise Problem(code)


def request_data(action, body):
    require(action in ACTIONS and isinstance(body, dict))
    expect = FIELDS if action == 'save' else {'link'} if action == 'switch' else set()
    require(body.keys() == expect and all(isinstance(v, str) for v in body.values()))
    if action == 'switch':
        link = body['link']
        require(link.startswith(('ss://', 'vless://')) and len(link.encode()) <= 8192)
        require(all(c.isprintable() for c in link))
        return (link + '\n').encode()
    if action != 'save':
        return b''
    stamp, route, mode = (body[k] for k in ('revision', 'default', 'ipv6'))
    require(re.fullmatch('[a-f0-9]{32}', stamp))
    require(route in ('direct', 'proxy') and mode in ('auto', 'block', 'proxy'))
    a, b = (body[k].replace('\r\n', '\n').encode() for k in ('proxy', 'direct'))
    for data in (a, b):
        require(len(data) <= 32768 and not re.search(rb'[\x00-\x08\x0b-\x1f\x7f]', data))
    return f'{stamp} {route} {mode} {len(a)} {len(b)}\n'.encode() + a + b


def read_rules(raw):
    header, sep, data = raw.partition(b'\n')
    revision, route, mode, pn, dn = header.decode().split()
    require(sep and 0 <= int(pn) <= 32768 and 0 <= int(dn) <= 32768 and
            int(pn) + int(dn) == len(data), 'unavailable')
    body = dict(revision=revision, default=route, ipv6=mode,
                proxy=data[:int(pn)].decode(), direct=data[int(pn):].decode())
    request_data('save', body)
    return body


def read_status(raw):
    lines = dict(line.split('=', 1) for line in raw.decode().split('\n') if '=' in line)
    def mib(k):
        value = lines.get(k, '')
        return round(int(value) / 1024, 1) if value.isdecimal() else None
    data = {k: lines[k] for k in ('model', 'version', 'ipv6', 'active6', 'default', 'lan', 'boot', 'server')}
    require(data['model'] in MODELS and lines['engine'] in ('sslocal', 'xray'), 'unavailable')
    data.update({k: lines[k] == '1' for k in ('running', 'firewall', 'client')})
    data.update(serverName=lines.get('serverName'), gfwCount=lines.get('gfwCount'), gfwDate=lines.get('gfwDate'),
                engine='ss' if lines['engine'] == 'sslocal' else 'xray',
                memory=mib('rss'), available=mib('ram_available_kib'), storage=mib('data_free_kib'),
                recommend=lines.get('engine_hint', 'unknown'))
    return data


class Session:
    def __init__(self, host, socket):
        self.host, self.socket = host, socket
        self.version = subprocess.check_output(['sh', ROOT / 'qformifi/qformifi', 'version']).strip()
        self.ssh = ['ssh', '-S', socket, '-T', '-o', 'ControlMaster=no', '-o', 'BatchMode=yes',
                    '-o', 'ProxyCommand=false', '-o', 'ClearAllForwardings=yes', 'root@' + host]

    def run(self, args, data=b'', env=None, timeout=120):
        result = subprocess.run(args, input=data, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                                timeout=timeout, env=env, start_new_session=True)
        if result.returncode:
            code = {255: 'offline', 127: 'version', 3: 'boot', 8: 'recovery'}
            if args[-1].startswith(CLI + ' panel '):
                code.update({2: 'invalid', 4: 'busy', 5: 'conflict', 7: 'unavailable', 8: 'recovery'})
            raise Problem(code.get(result.returncode, 'failed'))
        return result.stdout

    def call(self, action, body):
        data = request_data(action, body)
        require(self.run(self.ssh + [CLI + ' version'], timeout=15).strip() == self.version, 'version')
        if action == 'switch':
            # Reuse installer validation and rollback. Never put the link in argv or a URL.
            env = {k: v for k, v in os.environ.items() if not k.startswith('MIFI_')}
            env.update(MIFI_HOST=self.host, MIFI_SSH_SOCKET=self.socket)
            self.run(['sh', str(ROOT / 'install.sh'), '--stdin'], data, env, 300)
        else:
            cmd = ('panel ' if action in ('status', 'save', 'rules', 'gfw') else '') + action
            raw = self.run(self.ssh + [CLI + ' ' + cmd], data, timeout=300 if action in ('update', 'gfw') else 120)
            if action == 'rules':
                return read_rules(raw)
            if action == 'status':
                return read_status(raw)
        return {}


@contextlib.contextmanager
def connect(host):
    require(re.fullmatch(r'[A-Za-z0-9][A-Za-z0-9.:-]{0,252}', host))
    with tempfile.TemporaryDirectory(prefix='mifi-', dir='/tmp') as folder:
        socket = folder + '/control'
        args = ['ssh', '-M', '-S', socket, '-N', '-T', '-o', 'ControlPersist=no',
                '-o', 'ClearAllForwardings=yes', '-o', 'ForwardAgent=no', '-o', 'ForwardX11=no',
                '-o', 'ServerAliveInterval=15', '-o', 'ServerAliveCountMax=2', '-o', 'ConnectTimeout=15',
                '-o', 'HostKeyAlgorithms=+ssh-rsa', '-o', 'KexAlgorithms=+diffie-hellman-group14-sha1',
                'root@' + host]
        # Keep the foreground terminal for SSH authentication, but let the Python
        # server drain pending requests before closing the master on Ctrl+C.
        with subprocess.Popen(['sh', '-c', 'trap "" INT; exec "$@"', 'session', *args]) as master:
            try:
                while not os.path.exists(socket):
                    require(master.poll() is None, 'offline')
                    time.sleep(0.1)
                session = Session(host, socket)
                require(session.run(session.ssh + [CLI + ' version'], timeout=15).strip() == session.version,
                        'version')
                yield session
            finally:
                if master.poll() is None:
                    master.terminate()
                    try:
                        master.wait(timeout=4)
                    except subprocess.TimeoutExpired:
                        master.kill()


class Handler(BaseHTTPRequestHandler):
    timeout = 12

    def log_message(self, *args):
        pass

    def reply(self, status, content, kind='application/json'):
        if isinstance(content, dict):
            content = json.dumps(content).encode()
        self.send_response(status)
        self.send_header('Content-Type', kind + '; charset=utf-8')
        self.send_header('Content-Length', str(len(content)))
        self.send_header('Cache-Control', 'no-store')
        self.send_header('X-Content-Type-Options', 'nosniff')
        self.send_header('X-Frame-Options', 'DENY')
        self.send_header('Referrer-Policy', 'no-referrer')
        self.send_header('Content-Security-Policy', "default-src 'none'; script-src 'self'; style-src 'self'; "
                         "connect-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'")
        self.end_headers()
        self.wfile.write(content)

    def same_host(self):
        return self.headers.get_all('Host') == [self.server.authority]

    def do_GET(self):
        if not self.same_host() or self.path not in ASSETS:
            return self.reply(404, b'')
        name, kind = ASSETS[self.path]
        self.reply(200, asset_bytes(name), kind)

    def do_POST(self):
        try:
            require(self.same_host() and self.headers.get_all('Origin') == ['http://' + self.server.authority]
                    and hmac.compare_digest(self.headers.get('X-QforMiFi-Token', '').encode(),
                                            self.server.token.encode()), 'auth')
            require(self.path.startswith('/api/') and self.headers.get_content_type() == 'application/json')
            require('Transfer-Encoding' not in self.headers and len(self.headers.get_all('Content-Length', [])) == 1)
            length = int(self.headers['Content-Length'])
            require(0 < length <= 160 * 1024)
            body = self.rfile.read(length)
            require(len(body) == length)
            action = self.path[5:]
            require(action in ACTIONS)
            payload = json.loads(body.decode())
            require(self.server.busy.acquire(False), 'busy')
            try:
                response = self.server.session.call(action, payload)
            finally:
                self.server.busy.release()
        except Problem as exc:
            error = str(exc)
        except (ValueError, TypeError, KeyError, RecursionError):
            error = 'invalid'
        except (subprocess.TimeoutExpired, TimeoutError):
            error = 'timeout'
        except OSError:
            error = 'offline'
        else:
            return self.reply(200, dict(ok=True, **response))
        self.reply(STATUS.get(error, 502), dict(ok=False, error=error))


class Manager(ThreadingHTTPServer):
    # Let a pending change finish before releasing the SSH connection on Ctrl+C.
    daemon_threads = False

    def __init__(self, session, port=0):
        super().__init__(('127.0.0.1', port), Handler)
        self.session, self.busy = session, threading.Lock()
        self.authority = '127.0.0.1:' + str(self.server_port)
        self.token = secrets.token_urlsafe(32)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--model', choices=MODELS, default=os.getenv('MIFI_MODEL', 't9'))
    parser.add_argument('--host', default=os.getenv('MIFI_HOST'))
    args = parser.parse_args()
    host = args.host or GATEWAYS.get(args.model, '192.168.0.1')
    try:
        with connect(host) as session, Manager(session) as server:
            print('Open this private URL on this computer. Ctrl+C to quit.\n'
                  '在本机浏览器打开下方私密链接。按 Ctrl+C 退出。', flush=True)
            print(f'http://{server.authority}/#{server.token}', flush=True)
            server.serve_forever()
    except KeyboardInterrupt:
        pass
    except (OSError, Problem, subprocess.SubprocessError) as exc:
        if isinstance(exc, Problem) and str(exc) == 'version':
            raise SystemExit('Use the release installed on the hotspot. 请使用与热点相同版本的完整发行包。')
        raise SystemExit('Check the host and SSH connection. 请检查热点地址和 SSH 连接。')


if __name__ == '__main__':
    main()
