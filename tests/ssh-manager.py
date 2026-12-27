"""Only invoked by network.sh inside its disposable, isolated network."""
import os
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from manage import connect, Problem


def reject(reason, fields):
    try:
        session.call('save', fields)
    except Problem as error:
        assert str(error) == reason, str(error)
    else:
        raise AssertionError('unexpected success')


if os.environ.get('THROWAWAY') != 'yes' or Path('/proc/self/ns/net').samefile('/proc/1/ns/net'):
    raise SystemExit(2)
with connect('192.168.0.1') as session:
    status = session.call('status', {})
    assert status['client'] and status['running'] and status['firewall']
    assert status['engine'] == 'ss' and status['model'] == 't9'
    assert status['serverName'] == 'Original'
    assert status['server'] == os.environ['TEST_NODE'].split('#')[0].rsplit('@', 1)[1]
    original = session.call('rules', {})
    updated = dict(original, proxy=original['proxy'] + '\n# 测试\nexample.org')
    reject('invalid', dict(original, direct='!bad name'))
    assert session.call('rules', {}) == original
    session.call('save', updated)
    reject('conflict', original)
    assert session.call('status', {})['running']
    assert session.call('rules', {})['proxy'] == updated['proxy']
    session.call('stop', {})
    session.call('save', dict(original, revision=session.call('rules', {})['revision']))
    assert not session.call('status', {})['running']
    assert session.call('rules', {}) == original
    session.call('switch', {'link': os.environ.pop('TEST_NODE')})
    assert session.call('status', {})['running']
print('SSH manager tests passed')
