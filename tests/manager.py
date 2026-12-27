"""Exercise the real loopback server without root or a hotspot."""
import http.client
import json
from pathlib import Path
import subprocess
import sys
import threading
import unittest
from unittest.mock import Mock, patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import manage

REV = '0123456789abcdef' * 2
RULES = dict(default='direct', ipv6='auto', proxy='example.org\n# 测试', direct='', revision=REV)


class Transport(unittest.TestCase):
    def setUp(self):
        self.session = manage.Session('example.test', '/tmp/unused')
        self.session.run = Mock(return_value=self.session.version)

    def test_frames(self):
        frame = manage.request_data('save', RULES)
        self.assertEqual(manage.read_rules(frame), RULES)
        with self.assertRaises(manage.Problem):
            manage.read_rules(frame[:-1])
        with self.assertRaises(manage.Problem):
            manage.read_rules(frame + b'!')
        self.assertEqual(manage.request_data('save', dict(RULES, proxy=RULES['proxy'].replace('\n', '\r\n'))), frame)

    def test_reject_before_ssh(self):
        for action, data in [('reboot', {}), ('start', {'cmd': 'uptime'}), ('stop', []),
                             ('switch', {'link': 'ss://bad\naddress'}), ('switch', {'link': []}),
                             ('switch', {'link': 'file:///tmp/test'}), ('gfw', {'url': 'http://example.test'})]:
            with self.assertRaises(manage.Problem):
                self.session.call(action, data)
        for fields in [{'proxy': '好'*11000}, {'direct': 'a\x00'}, {'ipv6': 'other'},
                       {'default': 'direct\n'}, {'revision': 'bad'}, {'x': None}]:
            with self.assertRaises(manage.Problem):
                self.session.call('save', dict(RULES, **fields))
        self.session.run.assert_not_called()
        for host in ['-oProxyCommand', 'user@localhost', 'abc def', 'a\n']:
            with self.assertRaises(manage.Problem), manage.connect(host):
                self.fail()

    def test_manual_gfw(self):
        self.assertEqual(self.session.call('gfw', {}), {})
        args, data = self.session.run.call_args.args
        self.assertEqual(args[-1], manage.CLI + ' panel gfw')
        self.assertEqual(data, b'')

    def test_script_compaction(self):
        # Keep token boundaries at newlines and preserve spaces in literals.
        source = br"""const title = 'a\'s = x : y'
    const button = () => "yes (or) no"
    const pattern = /a = b/
    return
    { title }
"""
        with patch.object(Path, 'read_bytes', return_value=source):
            script = manage.asset_bytes('app.js')
        self.assertIn(br"'a\'s = x : y'", script)
        self.assertIn(b'"yes (or) no"', script)
        self.assertIn(b'/a = b/', script)
        self.assertIn(b'return\n{', script)

    def test_switch(self):
        with patch.dict('os.environ', {'MIFI_LAN': 'invalid', 'MIFI_MODEL': 't9'}):
            self.session.call('switch', {'link': 'ss://private'})
        args, data, env, _ = self.session.run.call_args.args
        self.assertEqual(args[-1], '--stdin')
        self.assertNotIn('private', str(args))
        self.assertEqual(data, b'ss://private\n')
        self.assertNotIn('MIFI_LAN', env)
        self.assertNotIn('MIFI_MODEL', env)
        self.assertEqual(env['MIFI_HOST'], self.session.host)
        self.assertEqual(env['MIFI_SSH_SOCKET'], self.session.socket)
        self.session.run = Mock(return_value=b'v9.9.9')
        with self.assertRaisesRegex(manage.Problem, 'version'):
            self.session.call('switch', {'link': 'ss://private'})
        self.session.run.assert_called_once()

    def test_status(self):
        for model in manage.MODELS:
            for engine in ['xray', 'sslocal']:
                raw = f'''model={model}
version=v1.4.3
boot=manual
lan=br0
engine={engine}
client=1
firewall=1
running=1
rss=2048
ram_available_kib=32768
data_free_kib=unknown
engine_hint=ss
server=example.org:443
default=direct
ipv6=auto
active6=block
PASSWORD=test-secret
'''
                result = manage.read_status(raw.encode())
                self.assertIsNone(result['serverName'])
                self.assertIsNone(result['gfwCount'])
                downloaded = manage.read_status(raw.encode() + b'gfwCount=28482\ngfwDate=2026-12-26\n')
                self.assertEqual(downloaded['gfwCount'], '28482')
                self.assertEqual(downloaded['gfwDate'], '2026-12-26')
                name = '华盛顿=DC\u2028server=other:80'
                named = manage.read_status((raw + 'serverName=' + name + '\n').encode())
                self.assertEqual(named['serverName'], name)
                self.assertEqual(named['server'], 'example.org:443')
                self.assertNotIn('test-secret', str(result))
                self.assertEqual(result['memory'], 2)
                self.assertIsNone(result['storage'])
                self.assertEqual(result['engine'], 'ss' if engine == 'sslocal' else 'xray')


class BrowserAPI(unittest.TestCase):
    def setUp(self):
        self.session = Mock()
        self.session.call.return_value = {}
        self.server = manage.Manager(self.session)
        self.thread = threading.Thread(target=self.server.serve_forever, args=(0.03,))
        self.thread.start()
        self.headers = {'Origin': 'http://' + self.server.authority,
                        'X-QforMiFi-Token': self.server.token, 'Content-Type': 'application/json'}

    def tearDown(self):
        self.server.shutdown()
        self.thread.join()
        self.server.server_close()

    def request(self, path='/api/status', method='POST', payload=b'{}', **headers):
        conn = http.client.HTTPConnection(self.server.authority, timeout=4)
        conn.request(method, path, payload, dict(self.headers, **headers))
        result = conn.getresponse()
        self.assertEqual(result.getheader('Cache-Control'), 'no-store')
        self.assertIn("frame-ancestors 'none'", result.getheader('Content-Security-Policy'))
        raw = result.read()
        self.assertNotIn(self.server.token.encode(), raw)
        conn.close()
        return result.status, raw

    def test_routes(self):
        self.assertEqual(self.server.server_address[0], '127.0.0.1')
        for path in manage.ASSETS:
            self.assertEqual(self.request(path, 'GET')[0], 200)
        for path in ['/../install.sh', '/api/status', '/settings.conf']:
            self.assertEqual(self.request(path, 'GET')[0], 404)
        for override in [{'Host': 'other.test'}, {'Origin': 'null'}, {'Origin': 'https://other.test'},
                         {'X-QforMiFi-Token': 'bad'}]:
            self.assertEqual(self.request('/api/stop', **override)[0], 403)
        self.assertEqual(self.request(**{'Content-Type': 'text/plain'})[0], 400)
        self.assertEqual(self.request(payload=b'[')[0], 400)
        self.assertEqual(self.request(**{'Content-Length': '200000'})[0], 400)
        self.assertEqual(self.request('/api/reboot')[0], 400)
        self.session.call.assert_not_called()
        self.assertTrue(json.loads(self.request()[1])['ok'])
        self.session.call.assert_called_once_with('status', {})

    def test_failures(self):
        with self.server.busy:
            self.assertEqual(self.request()[0], 409)
        self.session.call.assert_not_called()
        for exc, message in [(subprocess.TimeoutExpired('private', 1), 'timeout'),
                             (manage.Problem('conflict'), 'conflict'), (OSError('private'), 'offline')]:
            self.session.call.side_effect = exc
            self.assertEqual(json.loads(self.request()[1]), dict(ok=False, error=message))


if __name__ == '__main__':
    unittest.main()
