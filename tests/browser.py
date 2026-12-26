"""Exercise the shipped UI in Chrome against a loopback-only simulated hotspot."""

import gzip
import os
import shutil
import sys
from pathlib import Path
from threading import Thread

from playwright.sync_api import expect, sync_playwright

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import manage

MODELS = {
    't9': 'Franklin T9', 't10': 'Franklin T10', 'a10': 'Franklin A10',
    'linkzone2': 'Alcatel LINKZONE 2', 'tmohs1': 'T-Mobile Hotspot',
    'turbo2': 'AT&T Turbo Hotspot 2',
}


class Fixture:
    """Use the actual HTTP manager and its validation, without an SSH session."""

    def __init__(self):
        self.calls, self.reject = [], {}
        self.rules = dict(default='direct', ipv6='auto', revision='a' * 32,
                          direct='mobile.hotspot\nhotspot.webui\n', proxy='# note\nexample.com\n')
        self.status = dict(version='v1.4.1', model='t9', running=True, engine='ss',
                           client=True, firewall=True, ipv6='auto', active6='proxy',
                           default='direct', lan='br0', boot='manual', memory=8,
                           available=65, storage=12, recommend='ss', server='node.example:443')

    def call(self, name, data):
        manage.request_data(name, data)
        self.calls.append((name, data))
        if name in self.reject:
            raise manage.Problem(self.reject.pop(name))
        if name == 'status':
            return self.status
        if name == 'rules':
            return self.rules
        if name == 'save':
            if data['revision'] != self.rules['revision']:
                raise manage.Problem('conflict')
            self.rules = dict(data, revision='b' * 32)
            self.status.update(default=data['default'], ipv6=data['ipv6'])
        elif name in ('start', 'stop', 'restart', 'switch', 'update'):
            active = name != 'stop'
            self.status.update(running=active, client=active, firewall=active,
                               active6='proxy' if active else 'unknown')
            if name == 'switch':
                self.status.update(engine='ss' if data['link'].startswith('ss://') else 'xray')
        else:
            raise manage.Problem('invalid')
        return {}


def exercise(server, browser):
    s = server.session
    base = 'http://' + server.authority
    page = browser.new_page(locale='en-US', viewport={'width': 1280, 'height': 900})
    errors = []
    page.on('pageerror', lambda exc: errors.append(str(exc)))

    def local_only(route):
        if route.request.url.startswith(base + '/'):
            route.continue_()
        else:
            errors.append('unexpected external request')
            route.abort()

    page.route('**/*', local_only)

    def el(key):
        return page.locator('#' + key)

    def ready():
        expect(el('refresh')).to_be_enabled()

    def click(key):
        el(key).click()
        ready()

    def confirm(key):
        el(key).click()
        expect(el('confirm')).to_be_visible()
        click('proceed')
        expect(el('confirm')).to_be_hidden()

    def fits():
        assert page.evaluate('document.documentElement.scrollWidth <= window.innerWidth')
        assert page.evaluate("""Array.from(document.querySelectorAll('dialog[open],button:not([hidden])'))
                             .every(e => !e.clientWidth || e.scrollWidth <= e.clientWidth + 1)""")

    page.goto(base + '/')
    expect(el('notice')).to_contain_text('full URL')
    expect(el('toggle')).to_be_disabled()
    assert not s.calls
    # Navigate from a different document, as when opening the printed URL.
    page.goto('about:blank')
    page.goto(base + '/#' + server.token)
    ready()
    assert page.url == base + '/'
    assert s.calls == [('status', {}), ('rules', {})]
    expect(el('running')).to_have_text('Running')
    expect(el('active6')).to_have_text('Routing enabled')
    expect(el('directCount')).to_have_text('2')
    expect(el('proxyCount')).to_have_text('1')
    expect(el('save')).to_be_disabled()
    assert s.status['server'] not in page.content()
    click('reveal')
    expect(el('address')).to_have_text(s.status['server'])
    fits()
    page.reload()
    ready()
    assert s.status['server'] not in page.content()
    page.evaluate("location.hash = 'expired'")
    expect(el('notice')).to_contain_text('full URL')
    page.evaluate('value => location.hash = value', server.token)
    expect(el('running')).to_have_text('Running')
    ready()
    click('language')
    expect(el('toggle')).to_have_text('停止')
    expect(el('routing')).to_have_text('分流规则')
    for width in (1280, 320):
        page.set_viewport_size({'width': width, 'height': 740})
        for model, title in MODELS.items():
            s.status.update(model=model)
            click('refresh')
            expect(el('model')).to_have_text(title)
            fits()
        click('language')
    click('language')
    expect(el('toggle')).to_have_text('Stop')

    el('toggle').click()
    el('cancel').click()
    assert ('stop', {}) not in s.calls
    confirm('toggle')
    expect(el('running')).to_have_text('Stopped')
    expect(el('restart')).to_be_disabled()
    expect(el('active6')).to_have_text('—')

    el('default').select_option('proxy')
    el('ipv6').select_option('block')
    el('direct').fill('mobile.hotspot\nhotspot.webui\n192.0.2.0/24\n')
    el('proxy').fill('汉' * 11000)
    expect(el('save')).to_be_disabled()
    expect(el('tip')).to_contain_text('32 KiB')
    el('proxy').fill('example.org\n')
    expect(el('dirty')).to_be_visible()
    expect(el('switch')).to_be_disabled()
    click('refresh')
    expect(el('proxy')).to_have_value('example.org\n')
    el('save').click()
    expect(el('explain')).to_contain_text('stay stopped')
    fits()
    click('proceed')
    assert ('save', {'direct': 'mobile.hotspot\nhotspot.webui\n192.0.2.0/24\n',
                     'proxy': 'example.org\n', 'ipv6': 'block', 'default': 'proxy',
                     'revision': 'a' * 32}) in s.calls
    expect(el('running')).to_have_text('Stopped')
    expect(el('save')).to_be_disabled()
    expect(el('notice')).to_have_text('Rules saved.')
    confirm('toggle')
    confirm('restart')
    confirm('update')
    assert all((action, {}) in s.calls for action in ('stop', 'start', 'restart', 'update'))

    s.status['recommend'] = 'low'
    click('refresh')
    el('switch').click()
    expect(el('recommend')).to_contain_text('Limited resources')
    expect(el('link')).to_be_focused()
    expect(el('link')).to_have_attribute('type', 'password')
    el('link').fill('unsupported://fixture')
    expect(el('proceed')).to_be_disabled()
    page.keyboard.press('Escape')
    expect(el('link')).to_have_value('')
    for scheme, client in [('vless', 'VLESS + REALITY + Vision'), ('ss', 'Shadowsocks')]:
        link = scheme + '://fixture-private-link#Test server'
        el('switch').click()
        el('link').fill(link)
        fits()
        click('proceed')
        expect(el('engine')).to_have_text(client)
        assert ('switch', {'link': link}) in s.calls
        assert page.evaluate('({...sessionStorage})') == {'token': server.token}
        assert page.evaluate('localStorage.length') == 0
        expect(el('link')).to_have_value('')
        assert link not in page.content()
        expect(el('proxy')).to_have_value('example.org\n')

    # A conflicting edit or a failed reload must leave the draft intact.
    s.rules.update(revision='c' * 32, proxy='updated.example\n')
    el('proxy').fill('draft.example')
    confirm('save')
    expect(el('notice')).to_contain_text('Rules changed')
    expect(el('proxy')).to_have_value('draft.example')
    s.reject['rules'] = 'offline'
    confirm('discard')
    expect(el('notice')).to_contain_text('SSH')
    expect(el('proxy')).to_have_value('draft.example')
    expect(el('save')).to_be_disabled()
    confirm('discard')
    expect(el('proxy')).to_have_value('updated.example\n')
    expect(el('dirty')).to_be_hidden()
    s.status.update(available=None, memory=0, firewall=False)
    click('refresh')
    expect(el('available')).to_have_text('—')
    expect(el('memory')).to_have_text('0 MiB')
    expect(el('running')).to_have_text('Check service')
    s.reject['update'] = 'recovery'
    confirm('update')
    expect(el('notice')).to_contain_text('Keep the hotspot powered on')
    expect(el('notice')).to_contain_text('/data/qformifi/.rules.*')
    click('refresh')
    s.reject['update'] = 'boot'
    confirm('update')
    expect(el('notice')).to_contain_text('reinstall before rebooting')
    click('language')
    expect(el('notice')).to_contain_text('开机自启注册失败')
    click('language')
    click('refresh')
    s.reject['status'] = 'version'
    confirm('update')
    expect(el('notice')).to_contain_text('matching')
    expect(el('switch')).to_be_disabled()
    assert not errors, errors
    page.close()


class Hotspot:
    """Simulate the HTTPS wire format. Keep the real browser adapter and UI."""

    def __init__(self):
        self.token = 'f' * 64
        self.status = dict(version='v1.4.1', model='t10', running=1, engine='xray', client=1,
                           firewall=1, ipv6='auto', active6='proxy', default='direct', lan='br0',
                           boot='sysv', rss=11672, ram_available_kib=53964, data_free_kib=1610,
                           engine_hint='xray', server='test.example:443')
        self.stats = dict(rxRate=2348810, txRate=132120, today=663482368, month=5221423302,
                          reason6='TCP and UDP passed')
        self.nodes = {1: ('Seattle', 'xray'), 2: ('Portland', 'xray'), 3: ('New York', 'ss')}
        self.auto, self.active = 0, 1
        self.proxy, self.direct = b'my.example\n', b'mobile.hotspot\nhotspot.webui\n'
        self.rev = b'a' * 32
        self.job, self.action, self.error = 'idle', 'update', ''
        self.reject, self.drop, self.hold, self.delayed = {}, False, False, []
        self.restore = self.password = self.expired = self.offline = False

    def handle(self, action, body):
        def fields(d):
            return ''.join(f'{k}={v}\n' for k, v in d.items())

        if action == 'login':
            return self.token
        if action == 'job':
            return fields(dict(state=self.job, action=self.action, error=self.error))
        if action == 'status':
            return fields(self.status)
        if action == 'stats':
            return (fields(self.stats) + 'client=192.0.2.3\t02:00:00:00:00:03\tPhone\n'
                    'client=192.0.2.4\t02:00:00:00:00:04\tTablet\n')
        if action in ('t9info', 't9imei'):
            assert self.status['model'] == 't9' and not body
            result = dict(software='R717F21.FR.1311', firmware='R717F21.FR.M1311', web='R717F21.FR.A1311')
            result.update({'imei': '000000000001234'} if action == 't9imei' else {'last4': '1234'})
            return fields(result)
        if action == 'diagnose':
            return fields(dict(self.stats, service='ok', firewall='ok', route='unknown',
                               dns='ok', node='fail'))
        if action == 'logs':
            return 'Sample redacted log <img src="https://unexpected.example">'
        if action == 'nodes':
            return f'auto\t{self.auto}\n' + ''.join(
                f'{i}\t{name}\t{engine}\t{int(i == self.active)}\n'
                for i, (name, engine) in self.nodes.items())
        if action == 'rules':
            return (b'%s %s %s %d %d\n' % (self.rev, self.status['default'].encode(),
                    self.status['ipv6'].encode(), len(self.proxy), len(self.direct))
                    + self.proxy + self.direct)
        if action == 'ping':
            assert int(body) in self.nodes
            return '35'
        if action == 'backup':
            assert body == b'example-secret\n'
            return b'\x00encrypted backup fixture\xff'
        if action == 'restore':
            self.restore = True
        elif action == 'password':
            assert body == b'sample-password\n7'
            self.password = True
        elif action == 'save':
            spec, lists = body.split(b'\n', 1)
            rev, default, ipv6, p, d = spec.split()
            assert rev == self.rev and len(lists) == int(p) + int(d)
            self.proxy, self.direct = lists[:int(p)], lists[int(p):]
            self.status.update(default=default.decode(), ipv6=ipv6.decode())
            self.rev = b'b' * 32
        elif action == 'put':
            i, name, link = body.decode().rstrip('\n').split('\t')
            if int(i):
                assert not link
                self.nodes[int(i)] = (name, self.nodes[int(i)][1])
            else:
                assert link == 'ss://fixture'
                self.nodes[4] = (name, 'ss')
        elif action == 'use':
            self.active = int(body)
        elif action == 'remove':
            del self.nodes[int(body)]
        elif action == 'auto':
            self.auto = int(body)
        else:
            assert action == 'logout', action
        return b''


def mobile(browser):
    base = 'https://hotspot.test'
    page = browser.new_page(locale='en-US', viewport={'width': 390, 'height': 820}, color_scheme='light')
    page.clock.install()
    errors = []
    s = Hotspot()
    held_logins = []
    hold_login = False
    attempts = []
    page.on('pageerror', lambda exc: errors.append(str(exc)))
    # Playwright does not expose binary Blob uploads to route handlers on all
    # engines. Capture the request bytes before fetch, then pass it through.
    page.add_init_script("""const send = window.fetch
        window.fetch = async (url, options) => {
            if (url === '/ctl/restore')
                window.restoreBytes = [...new Uint8Array(await options.body.arrayBuffer())]
            return send(url, options)
        }""")

    def local_only(route):
        req = route.request
        path = req.url.removeprefix(base)
        if path in manage.ASSETS:
            name, kind = manage.ASSETS[path]
            return route.fulfill(content_type=kind, body=manage.asset_bytes(name))
        if path == '/favicon.ico':
            return route.fulfill(status=204)
        if not path.startswith('/ctl/') or req.method != 'POST':
            errors.append(f'unexpected request to {req.url}')
            return route.abort()
        action, body = path[5:], req.post_data_buffer or b''
        key = req.headers.get('x-qformifi-token')
        if action == 'login':
            assert key == 'login'
            attempts.append(path)
            if hold_login:
                held_logins.append(route)
                return
            if body != b'sample-password':
                return route.fulfill(status=403, body='auth')
        elif key != s.token or s.expired:
            return route.fulfill(status=403, body='auth')
        if s.offline:
            return route.abort()
        if action in s.reject:
            return route.fulfill(status=400, body=s.reject.pop(action))
        if s.hold and action == 'stats':
            s.delayed.append(route)
            return
        response = s.handle(action, body)
        if s.drop and action == 'save':
            s.job, s.action, s.drop = 'done', 'save', False
            return route.abort()
        return route.fulfill(content_type='application/octet-stream', body=response)

    page.route('**/*', local_only)

    def el(key):
        return page.locator('#' + key)

    def ready():
        expect(el('refresh')).to_be_enabled()

    def click(key):
        el(key).click()
        ready()

    def confirm(key):
        click(key)
        click('proceed')

    def go(tab):
        page.locator(f'[data-tab="{tab}"]').click()
        ready()
        expect(el(tab)).to_be_visible()
        fits()

    def fits():
        assert page.evaluate('document.documentElement.scrollWidth <= window.innerWidth')
        assert page.evaluate("""Array.from(document.querySelectorAll('dialog[open],button:not([hidden])'))
                             .every(e => !e.clientWidth || e.scrollWidth <= e.clientWidth + 1)""")

    def screenshots(language):
        output = os.environ.get('WEB_SCREENSHOTS')
        if not output:
            return
        folder = Path(output)
        folder.mkdir(parents=True, exist_ok=True)
        for device, width in [('phone', 390), ('desktop', 1280)]:
            page.set_viewport_size({'width': width, 'height': 820})
            fits()
            page.screenshot(path=folder / f'{device}-{language}.png', full_page=True)

    def login(password='sample-password'):
        el('password').fill(password)
        click('login button')
        expect(el('password')).to_have_value('')

    page.goto(base + '/')
    expect(el('login')).to_be_visible()
    expect(el('notice')).to_be_hidden()
    # The normal click helper waits until idle. Hold the real fetch to check
    # the visible state between a tap/Enter and the response.
    hold_login = True
    el('password').fill('wrong')
    with page.expect_request('**/ctl/login'):
        el('password').press('Enter')
    expect(el('password')).to_be_disabled()
    expect(el('password')).to_have_value('wrong')
    expect(el('login button')).to_be_disabled()
    expect(el('login button')).to_have_text('Signing in…')
    expect(el('login')).to_have_attribute('aria-busy', 'true')
    el('login').dispatch_event('submit')
    el('language').click()
    expect(el('login button')).to_have_text('正在登录…')
    expect(el('notice')).to_have_text('正在登录…')
    el('language').click()
    assert len(attempts) == len(held_logins) == 1
    held_logins.pop().fulfill(status=403, body='auth')
    ready()
    expect(el('notice')).to_contain_text('password')
    expect(el('notice')).not_to_contain_text('Signing in')
    expect(el('password')).to_be_enabled()
    expect(el('password')).to_be_focused()
    expect(el('password')).to_have_value('')
    expect(el('login button')).to_have_text('Sign in')
    expect(el('login')).to_have_attribute('aria-busy', 'false')
    el('password').fill('sample-password')
    with page.expect_request('**/ctl/login'):
        el('login button').click()
    expect(el('login button')).to_be_disabled()
    page.clock.fast_forward(31000)
    expect(el('notice')).to_contain_text('timed out')
    expect(el('password')).to_be_enabled()
    expect(el('password')).to_have_value('')
    held_logins.pop().abort()
    s.job = 'running'
    el('password').fill('sample-password')
    with page.expect_request('**/ctl/login'):
        el('login button').click()
    expect(el('password')).to_be_disabled()
    expect(el('login button')).to_have_text('Signing in…')
    held_logins.pop().fulfill(body=s.token)
    ready()
    assert len(attempts) == 3
    hold_login = False
    expect(el('password')).to_have_value('')
    expect(el('notice')).to_contain_text('still running')
    expect(el('login')).to_be_hidden()
    s.job = 'done'
    click('refresh')
    expect(el('home')).to_be_visible()
    expect(el('speed')).to_contain_text('2.2 MiB/s')
    expect(page.locator('#cell, #radio, [data-t="network"]')).to_have_count(0)
    expect(el('recent')).to_have_text('Recent devices · 2')
    expect(el('usage')).to_contain_text('TCP and UDP passed')
    expect(el('engine')).to_have_text('VLESS + REALITY + Vision')
    assert s.status['server'] not in page.content()
    screenshots('en')
    click('language')
    expect(el('recent')).to_have_text('近期设备 · 2')
    expect(el('usage')).to_contain_text('TCP 和 UDP 均通过')
    screenshots('zh')
    for width in (1280, 320):
        page.set_viewport_size({'width': width, 'height': 740})
        for model, title in MODELS.items():
            s.status.update(model=model)
            click('refresh')
            expect(el('model')).to_have_text(title)
            fits()
        click('language')
    click('language')
    page.emulate_media(color_scheme='dark')
    el('recent').click()
    expect(el('clients')).to_contain_text('Phone')
    s.stats.update(txRate='unknown')
    click('refresh')
    expect(el('speed')).to_contain_text('—')
    expect(el('clients')).to_contain_text('Tablet')
    fits()
    s.job = 'running'
    page.reload()
    expect(el('notice')).to_contain_text('still running')
    expect(el('toggle')).to_be_disabled()
    s.job = 'done'
    click('refresh')
    expect(el('running')).to_have_text('Running')
    s.active = 0
    go('nodes')
    expect(el('unlisted')).to_be_visible()
    s.active = 1
    click('refresh')
    expect(el('unlisted')).to_be_hidden()
    s.reject['ping'] = 'failed'
    click('list .item:first-child button:first-of-type')
    expect(el('notice')).to_contain_text('TCP connection failed')
    expect(el('list')).to_contain_text('Failed')
    click('list .item:first-child button:first-of-type')
    expect(el('list')).to_contain_text('35 ms')
    confirm('list .item:nth-child(2) .accent')
    assert s.active == 2
    confirm('failover')
    assert s.auto == 1
    click('language')
    expect(el('failover')).to_have_text('已开启')
    click('language')
    s.reject['put'] = 'invalid'
    click('add')
    el('name').fill('Duplicate')
    el('link').fill('ss://fixture')
    click('proceed')
    expect(el('notice')).to_contain_text('already saved')
    click('add')
    el('name').fill('测试节点')
    el('link').fill('ss://fixture')
    fits()
    click('proceed')
    assert s.nodes[4] == ('测试节点', 'ss')
    expect(el('link')).to_have_value('')
    click('list .item:last-child button:nth-of-type(3)')
    el('name').fill('<img> Test')
    click('proceed')
    expect(el('list')).to_contain_text('<img> Test')
    confirm('list .item:last-child button:last-child')
    assert 4 not in s.nodes
    go('routes')
    expect(el('presets button')).to_have_count(6)
    click('presets button:first-child')
    expect(el('dirty')).to_be_visible()
    assert 'spotify.com\n' in el('proxy').input_value()
    spotify = (manage.ROOT / 'qformifi' / 'proxy.txt').read_text().splitlines()
    assert el('proxy').input_value().splitlines()[1:] == [
        line for line in spotify if line and not line.startswith('#')]
    click('presets button:first-child')
    expect(el('dirty')).to_be_hidden()
    el('proxy').fill('# 测试\nmy.example')
    click('presets button:last-child')
    before = el('proxy').input_value()
    for key, policy in [('allProxy', 'proxy'), ('allDirect', 'direct')]:
        page.locator(f'[data-mode="{key}"]').click()
        expect(el('lists')).to_be_hidden()
        confirm('save')
        assert s.status['default'] == policy
        assert not [line for line in s.proxy.splitlines() if not line.startswith(b'#')]
        expect(el('lists')).to_be_hidden()
    page.locator('[data-mode="custom"]').click()
    expect(el('proxy')).to_have_value(before)
    confirm('save')
    assert s.proxy.decode() == before and s.direct == b'mobile.hotspot\nhotspot.webui\n'
    el('proxy').fill('another.example')
    s.drop = True
    confirm('save')
    expect(el('dirty')).to_be_visible()
    click('refresh')
    expect(el('dirty')).to_be_hidden()
    expect(el('proxy')).to_have_value('another.example')
    el('proxy').fill('local.example')
    click('refresh')
    expect(el('dirty')).to_be_visible()
    expect(el('proxy')).to_have_value('local.example')
    confirm('discard')
    go('tools')
    expect(el('imeiPath')).to_be_hidden()
    click('imeiHelp summary')
    paths = {'t9': 'About → Account', 't10': 'About → Account', 'a10': 'About',
             'tmohs1': 'Information → Device Information', 'turbo2': 'System → Device Information'}
    for model in MODELS:
        s.status.update(model=model)
        click('refresh')
        if model == 't9':
            read = 't9 [data-action=t9info]'
            expect(el(read)).to_be_visible()
            expect(el('about')).to_be_hidden()
            click(read)
            expect(el('about')).to_contain_text('•••• 1234')
            expect(el('about')).to_contain_text('R717F21.FR.A1311')
            assert '000000000001234' not in page.content()
            fits()
            click('full')
            expect(el('about')).to_contain_text('000000000001234')
            assert '000000000001234' not in page.evaluate("JSON.stringify({...sessionStorage,...localStorage})")
            page.clock.fast_forward(21000)
            expect(el('about')).to_be_empty()
            click(read)
            click('full')
            click('imeiHelp summary')
            expect(el('about')).to_be_empty()
            click('imeiHelp summary')
            s.reject['t9info'] = 'unavailable'
            click(read)
            expect(el('t9Tip')).to_contain_text('Could not read')
            expect(el('factory')).to_be_visible()
            click('language')
            expect(el('imeiHelp summary')).to_have_text('IMEI 与固件版本')
            click('language')
        else:
            expect(el('t9')).to_be_hidden()
            expect(el('about')).to_be_empty()
        if model == 'linkzone2':
            expect(el('imeiPath')).to_contain_text('white label')
            expect(el('factory')).to_be_hidden()
            assert el('factory').get_attribute('href') is None
        else:
            expect(el('imeiPath')).to_have_text(paths[model] + ' → IMEI')
            expect(el('factory')).to_have_attribute('href', 'http://hotspot.test/')
            expect(el('factory')).to_have_attribute('rel', 'noopener noreferrer')
        fits()
    click('language')
    expect(el('imeiHelp summary')).to_have_text('在哪里查看 IMEI')
    click('language')
    click('imeiHelp summary')
    click('diagnose')
    expect(el('checks')).to_contain_text('Failed')
    click('language')
    expect(el('checks')).to_contain_text('失败')
    click('language')
    click('logs')
    expect(el('log')).to_contain_text('<img')
    expect(page.locator('img')).to_have_count(0)
    with page.expect_download() as download:
        click('export')
    assert download.value.suggested_filename == 'QforMiFi-log.txt'
    click('backup')
    el('secret').fill('short')
    el('repeat').fill('short')
    expect(el('proceed')).to_be_disabled()
    el('secret').fill('example-secret')
    expect(el('mismatch')).to_be_visible()
    el('repeat').fill('example-secret')
    fits()
    with page.expect_download() as download:
        click('proceed')
    assert download.value.suggested_filename == 'QforMiFi-backup.qfm'
    expect(el('secret')).to_have_value('')
    s.reject['restore'] = 'invalid'
    click('restore')
    el('file').set_input_files(download.value.path())
    el('secret').fill('wrong-passphrase')
    click('proceed')
    expect(el('notice')).to_contain_text('backup file and its password')
    expect(el('checks')).to_be_hidden()
    expect(el('log')).to_be_hidden()
    click('restore')
    el('file').set_input_files(download.value.path())
    el('secret').fill('example-secret')
    click('proceed')
    assert s.restore
    assert bytes(page.evaluate('window.restoreBytes')) == b'example-secret\n\x00encrypted backup fixture\xff'
    click('change')
    el('current').fill('sample-password')
    expect(el('proceed')).to_be_disabled()
    el('secret').fill('7')
    el('repeat').fill('7')
    expect(el('proceed')).to_be_enabled()
    click('proceed')
    assert s.password
    expect(el('login')).to_be_visible()
    expect(el('current')).to_have_value('')
    assert page.evaluate('sessionStorage.length + localStorage.length') == 0
    login()
    click('logout')
    expect(el('login')).to_be_visible()
    login()
    assert page.evaluate('({...sessionStorage})') == {'mifi-session': s.token}
    # A delayed sample must not defer sign-out or repopulate private data.
    s.hold = True
    with page.expect_request('**/ctl/stats', timeout=10000):
        page.clock.fast_forward(6000)
    click('logout')
    assert page.evaluate('sessionStorage.length + localStorage.length') == 0
    s.hold = False
    login()
    s.delayed.pop().fulfill(status=403, body='auth')
    go('routes')
    assert page.evaluate("sessionStorage.getItem('mifi-session')") == s.token
    el('proxy').fill('unsaved.example')
    s.offline = True
    click('logout')
    click('cancel')
    expect(el('proxy')).to_have_value('unsaved.example')
    confirm('logout')
    expect(el('notice')).to_contain_text('Signed out locally')
    expect(el('login')).to_be_visible()
    expect(el('proxy')).to_have_value('')
    assert page.evaluate('sessionStorage.length + localStorage.length') == 0
    s.offline = False
    login()
    s.expired = True
    click('refresh')
    expect(el('login')).to_be_visible()
    expect(el('list')).to_be_empty()
    expect(el('log')).to_be_empty()
    assert page.evaluate('sessionStorage.length + localStorage.length') == 0
    assert not errors, errors
    page.close()


if __name__ == '__main__':
    assets = {name: manage.asset_bytes(name) for name, _ in manage.ASSETS.values()}
    size = sum(map(len, assets.values()))
    packed = sum(len(gzip.compress(asset)) for asset in assets.values())
    assert size <= 64 * 1024 and packed <= 32 * 1024, (size, packed)
    chrome = os.environ.get('CHROME_BIN') or shutil.which('google-chrome') or shutil.which('chromium')
    with manage.Manager(Fixture()) as server, sync_playwright() as playwright:
        assert set(MODELS) == set(manage.MODELS)
        Thread(target=server.serve_forever, daemon=True).start()
        try:
            with playwright.chromium.launch(executable_path=chrome) as browser:
                exercise(server, browser)
                mobile(browser)
        finally:
            server.shutdown()
    print(f'Browser checks passed on all six profiles at 320 and 1280 px. {size} bytes, {packed} compressed.')
