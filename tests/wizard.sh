#!/bin/sh
# Installer tests with a private pseudo-terminal and a fake SSH transport.
# No network, root, release build or changes outside the temporary tree.
set -eu
cd "$(dirname "$0")/.."
exec python3 - <<'PY'
import errno
import gzip
import hashlib
import os
from pathlib import Path
import pty
import select
import shlex
import shutil
import subprocess
import tarfile
import tempfile
import termios

shell = shlex.split(os.getenv('SH', 'sh'))
shell[0] = shutil.which(shell[0])
secret = 'never-print-this-value'
ss = f'ss://aes-256-gcm:{secret}@example.com:443'
uid = '00112233-4455-6677-8899-aabbccddeeff'
xr = (f'vless://{uid}@example.com:443?security=reality&flow=xtls-rprx-vision'
      '&sni=www.example.com&pbk=AQIDBAUGBwgJCgsMDQ4PEBESExQVFhcYGRobHB0eHyA')

with tempfile.TemporaryDirectory() as folder:
    root = Path(folder)
    payload = root / 'qformifi'
    payload.mkdir()
    archive = root / 'job.tar'
    args = root / 'ssh-args'
    installed = root / 'installed'
    installed.mkdir()
    (root / 'install.sh').write_text(Path('install.sh').read_text().replace('TMPDIR=/run', 'TMPDIR=$TEST_DIR'))
    device = Path('qformifi/device.sh').read_text().replace('base=/data/qformifi', 'base="$TEST_DIR/installed"')
    (payload / 'device.sh').write_text(device + r'''
identify() { printf '%s\n' "$TEST_BOARD" | board_id; }
sysv_available() { [ "$TEST_SYSV" = yes ]; }
free_kib() { echo 30000; }
''')
    for name in ['qformifi', 'panel.sh', 'web.sh', 'web-api.sh', 'insights.sh', 'nodes.sh', 'snapshot.sh', 'gfw.sh', 'LICENSE.mbedtls', 'settings.conf', 'direct.txt', 'proxy.txt',
                 'LICENSE.musl', 'README.txt', 'LICENSE.domain-list-community',
                 'LICENSE.shadowsocks-rust', 'LICENSE.Xray']:
        (payload / name).write_text('fixture\n')
    for name in ('sslocal', 'xray', 'probe6', 'mifiweb', 'LICENSES.xray'):
        (payload / (name + '.gz')).write_bytes(gzip.compress(b'test'))
    def stub(name, body):
        path = root / name
        path.write_text('#!/bin/sh\nset -eu\n' + body)
        path.chmod(0o700)

    stub('ssh', r'''
printf '%s\n' "$@" >"$TEST_DIR/ssh-args"
for last do :; done
case "$last" in
    'sh -s') /bin/sh -s ;;
    *) cat >"$TEST_DIR/job.tar"; exit "${TEST_RC:-0}" ;;
esac
''')
    stub('id', 'echo 0\n')
    # Capture the local upload too. Never execute setup in these tests.
    stub('sh', r'''
case "$1" in
    */install.sh) exec /bin/sh "$@" ;;
    */setup) tar -cf "$TEST_DIR/job.tar" -C "${1%/*}" qformifi setup; exit "${TEST_RC:-0}" ;;
    *) exit 11 ;;
esac
''')
    stub('curl', 'for url do :; done\ncat "$TEST_DIR/${url##*/}"\n')
    env = dict(PATH=folder + ':' + os.environ['PATH'], TMPDIR=folder, TEST_DIR=folder,
               TEST_BOARD='R717', TEST_SYSV='no', LANG='C', MIFI_HOST='192.0.2.1')
    def run(answers=(), options=('--wizard',), success=True, stdin=None, expect=None, **overrides):
        echoed = []
        archive.unlink(missing_ok=True)
        args.unlink(missing_ok=True)
        argv = shell + ['install.sh', *options]
        environ = {**env, **overrides}
        if stdin is not None:
            p = subprocess.run(argv, env=environ, cwd=folder, start_new_session=True,
                               input=stdin.encode(), stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=10)
            rc, out = p.returncode, p.stdout
        else:
            answers = list(answers)
            pid, fd = pty.fork()
            if pid == 0:
                os.chdir(folder)
                os.execve(shell[0], argv, environ)
            out = b''
            try:
                while True:
                    assert select.select([fd], [], [], 10)[0], 'timeout'
                    try:
                        part = os.read(fd, 4096)
                    except OSError as e:
                        if e.errno != errno.EIO:
                            raise
                        break
                    if not part:
                        break
                    out += part
                    if out.endswith(b'> '):
                        assert answers, 'unexpected prompt'
                        reply = answers.pop(0)
                        assert termios.tcgetattr(fd)[3] & termios.ECHO, 'input must be visible'
                        if reply.startswith(('ss://', 'vless://', 'bad-link')):
                            echoed.append(reply)
                        os.write(fd, (reply + '\n').encode())
                assert termios.tcgetattr(fd)[3] & termios.ECHO, 'terminal echo was not restored'
            finally:
                os.close(fd)
                rc = os.waitstatus_to_exitcode(os.waitpid(pid, 0)[1])
            assert not answers, 'missing prompt'
        text = out.decode()
        report = text.replace('\r', '')
        for value in echoed:
            assert '> ' + value + '\n' in report, 'link was not echoed'
            report = report.replace('> ' + value + '\n', '', 1)
        assert secret not in report and uid not in report, 'installer reprinted credentials'
        if expect is not None:
            assert rc == expect, (rc, expect, text)
        else:
            assert (rc == 0) == success, text
        assert not list(root.glob('qformifi.*')), 'installer left staging files'
        return text

    def check_request(model, engine, action='install', boot='manual', lan=''):
        with tarfile.open(archive) as tar:
            assert tar.extractfile('qformifi/request').read().decode().splitlines() == [model, lan, boot, action]
            assert ('qformifi/xray.gz' in tar.getnames()) == (engine in ('xray', 'keep'))
            assert ('qformifi/sslocal.gz' in tar.getnames()) == (engine in ('ss', 'keep'))
            assert ('qformifi/server.new' in tar.getnames()) == (engine != 'keep')
            assert 'qformifi/panel.sh' in tar.getnames()

    for board, model in [('R717', 't9'), ('Franklin T10', 't10'), ('Franklin A10', 'a10'),
                         ('MW43TM', 'linkzone2'), ('TMOHS1', 'tmohs1'), ('CT2MHS01', 'turbo2')]:
        output = run(['', ss, 'y'], TEST_BOARD=board)
        assert 'Detected model: ' + model in output and 'RAM ' in output
        check_request(model, 'ss')
    output = run(['', '2', '1', xr, '是'], TEST_BOARD='RT410', TEST_SYSV='yes', LANG='zh_CN.UTF-8')
    assert '请核对原运营商' in output and 'Xray' in output
    check_request('a10', 'xray', boot='sysv')
    output = run(['en', '1', ss, ''], MIFI_LANG='zh', TEST_BOARD='RT410')
    assert 'Cancelled.' in output and 't10' in output and not archive.exists()
    output = run(['zh', '192.0.2.5', 'tmohs1', ss, 'y'], MIFI_HOST='', TEST_BOARD='MDM9207')
    assert '请核对标签' in output and 'root@192.0.2.5' in args.read_text()
    check_request('tmohs1', 'ss')
    run(['', xr, 'y'], options=('--local', '--wizard'), MIFI_LAN='br0')
    assert not args.exists()
    check_request('t9', 'xray', lan='br0')
    run([''], MIFI_MODEL='a10', success=False)
    run([''], TEST_BOARD='R717 RT410', success=False)
    run([''], MIFI_BOOT='sysv', success=False)
    run(['', 'bad-link-' + secret], success=False)
    run(['', '\x03'], success=False)
    assert not archive.exists()
    for options in [('--wizard', '--stdin'), ('--wizard', '--check'), ('--check', '--wizard'),
                    ('--wizard', '--keep'), ('--local', '--wizard', ss), ('--wizard',)]:
        run(options=options, success=False, stdin='')
        assert not args.exists()
    run(stdin='', MIFI_ENGINE='ss', success=False)
    run([ss], options=())
    check_request('', 'ss', boot='')
    socket = folder + '/control path'
    run(options=('--check', '--stdin'), stdin=xr, MIFI_SSH_SOCKET=socket)
    check_request('', 'xray', action='check', boot='')
    flags = args.read_text().splitlines()
    assert flags[:2] == ['-S', socket] and 'ProxyCommand=false' in flags and 'BatchMode=yes' in flags
    assert 'root@192.0.2.1' in flags and uid not in args.read_text()
    run(options=('--local', '--stdin'), stdin=ss, MIFI_SSH_SOCKET=socket, success=False)
    run(options=('--stdin',), stdin=ss, MIFI_SSH_SOCKET=socket, MIFI_HOST='', success=False)
    run(options=('--stdin',), stdin=ss, MIFI_SSH_SOCKET='relative', success=False)
    run(options=('--keep',), stdin='')
    check_request('', 'keep', boot='')
    (installed / 'model').write_text('a10\n')
    (installed / 'boot').write_text('manual\n')
    (installed / 'settings.conf').write_text(f"METHOD='vless'\nPASSWORD='{secret}'\n")
    output = run(['', '', 'y'], TEST_BOARD='RT410')
    assert 'keep your current xray' in output
    check_request('a10', 'keep')
    run([''], TEST_BOARD='RT410', MIFI_MODEL='t10', success=False)
    assert not archive.exists()

    release = root / 'QforMiFi.tar.gz'
    with tarfile.open(release, 'w:gz') as tar:
        tar.add(root / 'install.sh', 'release/install.sh')
        tar.add(payload, 'release/qformifi')
    digest = hashlib.sha256(release.read_bytes()).hexdigest()
    (root / 'SHA256SUMS').write_text(digest + '  QforMiFi.tar.gz\n')
    for status in [3, 8, 255]:
        expected = 1 if status == 255 else status
        for options in [('--stdin',), ('--local', '--stdin'), ('--update',)]:
            run(options=options, stdin=ss, TEST_RC=str(status), expect=expected)
            assert archive.exists()
    # No local payload. Losing the full archive must not break a targeted
    # download. A corrupt checksum must fail before any SSH upload.
    payload.rename(root / 'source')
    release.unlink()
    for engine, link, other in [('ss', ss, 'xray'), ('xray', xr, 'sslocal')]:
        slim = root / ('QforMiFi-' + engine + '.tar.gz')
        with tarfile.open(slim, 'w:gz') as tar:
            tar.add(root / 'install.sh', 'release/install.sh')
            for item in (root / 'source').iterdir():
                if item.name != other + '.gz':
                    tar.add(item, 'release/qformifi/' + item.name)
        digest = hashlib.sha256(slim.read_bytes()).hexdigest()
        manifest = root / 'SHA256SUMS'
        manifest.write_text(digest + '  ' + slim.name + '\n')
        run(options=('--stdin',), stdin=link)
        check_request('', engine, boot='')
        with slim.open('ab') as fp:
            fp.write(b'corrupt')
        run(options=('--stdin',), stdin=link, success=False)
        assert not archive.exists()
    print('wizard tests passed:', os.getenv('SH', 'sh'))
PY
