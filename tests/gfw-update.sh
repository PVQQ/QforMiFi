#!/bin/sh
# Unprivileged refresh, rollback, supervisor config and list transaction tests.
# sh tools/build-web.sh native first. No Internet unless GFW_LIVE=yes.
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "${tmp:?}"' EXIT
base=$tmp/base run=$tmp/run
mkdir "$base" "$run"
cp qformifi/gfw.sh qformifi/panel.sh qformifi/proxy.txt qformifi/direct.txt "$base/"
cp install.sh "$base/update.sh"
gzip -c <build/mifiweb >"$base/mifiweb.gz"
sed "s/^SERVER=.*/SERVER='192.0.2.1'/; s/^PASSWORD=.*/PASSWORD='test'/" qformifi/settings.conf >"$base/settings.conf"
sed '/^\[ "\$(id -u)" = 0 \]/,$d' qformifi/qformifi >"$tmp/functions"
cat >>"$tmp/functions" <<'SH'
base=$MIFI_BASE run=$MIFI_RUN
unset CDPATH
running() { [ -f "$run/live" ]; }
fw_ok() { return 1; }
check() { load; check_lists; validate_client 127.0.0.1; }
restart() {
    echo restart >>"$run/events"
    if [ -e "$run/fail-once" ]; then rm "$run/fail-once"; return 1; fi
    load
    if [ "$gfw" = yes ]; then gfw_unpack "$base/gfw.db" "$run/gfw.list"; fi
}
case "$1" in
    panel)
        lock
        if [ "$2" = gfw ] && [ "$TEST_FETCH" != live ]; then
            export https_proxy=http://proxy.invalid
            if [ "$TEST_FETCH" = wget ]; then
                PATH=$run/bin
                wget() {
                    if [ "$1" = --help ]; then echo '--ca-certificate'; return; fi
                    echo request >>"$run/wget"
                    case " $* " in
                        *' --ca-certificate='*) [ -s "$work/roots" ] || return 1 ;;
                        *) echo incomplete; return 5 ;;
                    esac
                    cat "$run/input"
                }
            else
                curl() {
                    case "$*" in *'https://johnshall.github.io/Shadowrocket-ADBlock-Rules-Forever/sr_top500_banlist.conf') ;; *) return 1 ;; esac
                    echo request >>"$run/requests"
                    if [ "$TEST_FETCH" = retry ]; then
                        case " $* " in *' --cacert '*) ;; *) echo partial; return 60 ;; esac
                    fi
                    cat "$run/input"
                    [ "$TEST_FETCH" != truncated ]
                }
            fi
        fi
        . "$base/panel.sh" ;;
    generate)
        load
        check_lists
        gfw_unpack "$base/gfw.db" "$run/gfw.list" || exit 1
        write_config 192.168.0.1 ;;
esac
SH
export MIFI_BASE=$base MIFI_RUN=$run TEST_FETCH=ok
cli() { $SH "$tmp/functions" "$@"; }
SH=${SH:-sh}
panel() { cli panel "$@"; }
expect() {
    expected=$1; shift
    rc=0
    panel "$@" || rc=$?
    [ "$rc" = "$expected" ] && [ ! -d "$run.install" ] && [ ! -d "$run/lock" ] ||
        { echo "failure: $* ($rc), expected $expected"; exit 1; }
}
# Validate canonicalization, ignored keyword, network and nested rules, case,
# duplicate and non-adjacent parent suffixes. Unknown predicates fail closed.
feed() {
    printf '# build time: UTC 2026-12-26 10:10:10\r\n[General]\r\nipv6 = false\r\n[Rule]\r\n'
    printf 'DOMAIN-SUFFIX,m.X.test,proxy\r\nDOMAIN-SUFFIX,x.test,Proxy\nDOMAIN-SUFFIX,x.test,Proxy\n'
    printf 'DOMAIN-KEYWORD,gle,Proxy\nIP-CIDR,192.0.2.0/24,Proxy\nRULE-SET,https://nested.invalid/rules,Proxy\n'
    awk 'BEGIN { for (i=0;i<1200;i++) printf "DOMAIN-SUFFIX,n%04d.example,Proxy\n",i }'
    printf 'DOMAIN-SUFFIX,%s.test,Proxy\nFINAL,direct\n[MITM]\n' "$1"
}
printf 'resource_report() { :; }\n' >"$base/device.sh"
echo t9 >"$base/model"; echo manual >"$base/boot"
cp "$base/proxy.txt" "$tmp/original"
panel rules >"$tmp/original-frame"
stamp=$(awk 'NR==1 {print $1}' "$tmp/original-frame")
printf '# qfm gfw direct\n#|my.example\n' >"$tmp/p"
printf 'mobile.hotspot\nhotspot.webui\n#|my.lan\n' >"$tmp/d"
{
    echo "$stamp direct auto $(wc -c <"$tmp/p") $(wc -c <"$tmp/d")"
    cat "$tmp/p" "$tmp/d"
} >"$tmp/save"
expect 2 save <"$tmp/save"
test ! -f "$base/gfw.db"
feed a >"$run/input"
TEST_FETCH=retry; expect 0 gfw
test "$(wc -l <"$run/requests")" -eq 2
# Simulate older firmware with GNU wget and a stale root store, no curl.
mkdir "$run/bin"
for cmd in sh cat grep cut rmdir mkdir chmod mktemp md5sum ln rm head tail gzip mv cmp wc; do
    ln -s "$(command -v "$cmd")" "$run/bin/$cmd"
done
TEST_FETCH=wget; expect 0 gfw
test "$(wc -l <"$run/wget")" -eq 2
TEST_FETCH=ok
test ! -e "$run/events"
test ! -e "$run/gfw.list"
cmp "$tmp/original" "$base/proxy.txt"
cp "$base/gfw.db" "$tmp/old"
panel status >"$tmp/status"
grep -qx 'gfwCount=1202' "$tmp/status"
grep -qx 'gfwDate=2026-12-26' "$tmp/status"
expect 0 save <"$tmp/save"
expect 5 save <"$tmp/save"
cli generate
test "$(wc -l <"$run/gfw.list")" -eq 1202
grep -Fxq 'x.test' "$run/gfw.list"
grep -Fxq 'a.test' "$run/gfw.list"
grep -Fxq '.*' "$run/rules.acl"
grep -Fxq 'server=127.0.0.1#60056' "$run/dnsmasq.conf"
test "$(grep -c '^server=' "$run/dnsmasq.conf")" = 1
! grep -q 'my.example' "$run/rules.acl"
touch "$run/live"
expect 0 gfw
test ! -e "$run/events"
feed b >"$run/input"
TEST_FETCH=truncated; expect 1 gfw
TEST_FETCH=ok
for pattern in 's/^FINAL,direct/FINAL,proxy/' 's/^DOMAIN-SUFFIX,x.test/DOMAIN-SUFFIX,a..bad/' '/^FINAL/d' '/^DOMAIN-SUFFIX,n/d' 's/^DOMAIN-SUFFIX,b.test/DOMAIN-SUFFIX,*.bad/' ; do
    feed b | sed "$pattern" >"$run/input"
    expect 1 gfw
    cmp "$tmp/old" "$base/gfw.db"
done
feed b >"$run/input"
touch "$run/fail-once"
expect 1 gfw
cmp "$tmp/old" "$base/gfw.db"
test "$(wc -l <"$run/events")" -eq 2
grep -qx 'a.test' "$run/gfw.list"
expect 0 gfw
test "$(wc -l <"$run/events")" -eq 3
grep -qx 'b.test' "$run/gfw.list"
# Xray consumes the compact file directly. Leave dnsmasq and the ACL small.
cat >>"$base/settings.conf" <<'XR'
METHOD='vless'
PASSWORD='00000000-0000-4000-8000-000000000001'
SNI='example.com'
SHORT_ID='1234'
PUBLIC_KEY='AQIDBAUGBwgJCgsMDQ4PEBESExQVFhcYGRobHB0eHyA'
FINGERPRINT='chrome'
XR
cli generate
grep -Fq '"gfw":"' "$run/config.json"
grep -Fxq 'server=127.0.0.1#60054' "$run/dnsmasq.conf"
! grep -Fxq '.*' "$run/rules.acl"
if [ -x build/xray-amd64 ]; then build/xray-amd64 --test -c "$run/config.json"; fi
test ! -e "$run/gfw-tool"
# Real feed is opt-in, never part of an unattended run.
if [ "${GFW_LIVE:-}" = yes ]; then
    TEST_FETCH=live; expect 0 gfw
    panel status | grep '^gfw'
    wc -c "$run/gfw.list" "$base/gfw.db"
fi
echo "GFW update, mode switch and rollback passed ($SH)"
