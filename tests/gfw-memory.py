"""Compare SS or Xray with and without the GFW list on Linux.

Supply a compiled, LF-delimited list containing spotify.com. Run after the
native web and SS builds. Uses loopback only. The relay's RSS includes mmap
of the suffix file. For Xray, pass --xray-test with a native test binary
built with `go test -c ./qformifi` in the prepared Xray-core tree. Count
the decoded file on tmpfs in addition to the Go heap copy.
"""
import argparse
from contextlib import ExitStack
import importlib.util
import json
import os
import subprocess
from pathlib import Path
import re
import secrets
from statistics import median
import tempfile

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('ss', ROOT / 'tests/gfw-ss.py')
ss = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ss)


def memory(fields):
    return tuple(int(re.search('^' + k + r':\s+(\d+)', fields, re.M)[1]) for k in ('Rss', 'Pss'))


def measure(build, index):
    with ExitStack() as stack:
        tmp = Path(stack.enter_context(tempfile.TemporaryDirectory()))
        direct, remote = ss.resolver(stack, ss.PLAIN), ss.resolver(stack, ss.MATCHED)
        server, socks, dns, relay = ss.ports(4)
        conf = tmp / 'server.json'
        common = dict(server=ss.HOST, server_port=server, password=secrets.token_hex(16),
                      method='chacha20-ietf-poly1305', mode='tcp_and_udp', runtime={'mode': 'single_thread'})
        conf.write_text(json.dumps(common))
        local = ss.local_config(tmp, common, socks, dns, remote.server_address[1])
        if index is None:
            # Same client, shipped 25-domain ACL, no GFW helper.
            suffixes = [s for s in (ROOT / 'qformifi/proxy.txt').read_text().splitlines()
                        if s and not s.startswith('#')]
            acl = tmp / 'rules.acl'
            acl.write_text(acl.read_text().replace('.*\n', ''.join('||' + s + '\n' for s in suffixes)))
        ss.launch(stack, server, build / 'ssserver', '-c', conf, '-b', ss.EGRESS)
        client = ss.launch(stack, dns, build / 'sslocal', '-c', local)
        children = [client]
        if index:
            children.append(ss.launch(stack, relay, build / 'mifiweb', 'gfw-dns', index,
                                      ss.HOST, relay, direct.server_address[1], dns))
        for i in range(12):
            ss.lookup(relay if index else dns, f't{i}.spotify.com', ss.MATCHED)
            ss.lookup(relay if index else direct.server_address[1], f't{i}.example.invalid', ss.PLAIN)
        ss.probe(socks, ss.MATCHED, ss.EGRESS)
        ss.probe_udp(socks, ss.MATCHED, ss.EGRESS)
        ss.probe(socks, ss.PLAIN, ss.HOST)
        return tuple(map(sum, zip(*(memory(Path(f'/proc/{p.pid}/smaps_rollup').read_text()) for p in children))))


def measure_xray(binary, index):
    env = dict(os.environ, GFW_RSS_SAMPLE='yes', GFW_TEST_LIST=str(index.resolve()) if index else '')
    report = subprocess.check_output([binary, '-test.run=^TestGFWProcessMemory$', '-test.v'],
                                     env=env, text=True)
    tmpfs = (index.stat().st_size + 1023) // 1024 if index else 0
    return tuple(value + tmpfs for value in memory(report))


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('index', type=Path)
    parser.add_argument('--xray-test', type=Path)
    parser.add_argument('--pairs', type=int, default=9)
    parser.add_argument('--build', type=Path, default=ROOT / 'build')
    args = parser.parse_args()
    assert args.pairs > 0 and b'spotify.com' in args.index.read_bytes().splitlines()
    sample, target = (measure_xray, args.xray_test) if args.xray_test else (measure, args.build)
    if args.xray_test:
        print('Xray configured without listeners, including decoded list on tmpfs')
    deltas = []
    for n in range(args.pairs):
        values = {index: sample(target, index)
                  for index in ([args.index, None] if n % 2 else [None, args.index])}
        baseline, gfw = values[None], values[args.index]
        delta = tuple(b - a for a, b in zip(baseline, gfw))
        deltas.append(delta)
        print('KiB (RSS, PSS) base', baseline, 'GFW', gfw, 'increment', delta)
    for name, col in zip(('RSS', 'PSS'), zip(*deltas)):
        print(f'{name} delta in KiB: median={median(col)}, min={min(col)}, max={max(col)}')
