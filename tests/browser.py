"""Exercise the shipped UI in Chrome against a loopback-only simulated hotspot."""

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
        self.status = dict(version='v1.3.0', model='t9', running=True, engine='ss',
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

    def screenshots(language):
        output = os.environ.get('WEB_SCREENSHOTS')
        if not output:
            return
        folder = Path(output)
        folder.mkdir(parents=True, exist_ok=True)
        for device, width in [('phone', 390), ('desktop', 1280)]:
            page.set_viewport_size({'width': width, 'height': 800})
            fits()
            page.screenshot(path=folder / f'{device}-{language}.png', full_page=True)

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
    screenshots('en')
    click('language')
    expect(el('toggle')).to_have_text('停止')
    expect(el('routing')).to_have_text('分流规则')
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


if __name__ == '__main__':
    size = sum((manage.ROOT / 'web' / name).stat().st_size for name, _ in manage.ASSETS.values())
    assert size <= 45 * 1024, size
    chrome = os.environ.get('CHROME_BIN') or shutil.which('google-chrome') or shutil.which('chromium')
    with manage.Manager(Fixture()) as server, sync_playwright() as playwright:
        assert set(MODELS) == set(manage.MODELS)
        Thread(target=server.serve_forever, daemon=True).start()
        try:
            with playwright.chromium.launch(executable_path=chrome) as browser:
                exercise(server, browser)
        finally:
            server.shutdown()
    print(f'Browser checks passed on all six profiles at 320 and 1280 px. UI size {size} bytes.')
