#!/bin/sh
# Exercise the real link parser and node store using a fake supervisor,
# installer and TCP probe. No sockets, privileges or device writes.
set -eu
cd "$(dirname "$0")/.."
SH=${SH:-sh}
tmp=$(mktemp -d)
pid=''
cleanup() {
    if [ -n "$pid" ]; then kill "$pid" 2>/dev/null || :; wait "$pid" 2>/dev/null || :; fi
    rm -rf "${tmp:?}"
}
trap cleanup EXIT
base=$tmp/base run=$tmp/run
mkdir "$base" "$run"
export MIFI_BASE="$base" MIFI_RUN="$run"
sed '/^main "\$@"/,$d' install.sh >"$base/update.sh"
cat >>"$base/update.sh" <<'HELPER'
case "$1" in
    --parse) read_link ;;
    --node)
        [ -z "${MIFI_REQUIRE_PID:-}" ] || [ "$MIFI_REQUIRE_PID" = "$(cat "$MIFI_RUN/main.pid")" ] || exit 5
        if [ -s "$MIFI_RUN/rc" ]; then exit "$(cat "$MIFI_RUN/rc")"; fi
        read_link >"$MIFI_RUN/parsed" || exit 2
        cp "$MIFI_RUN/parsed" "$MIFI_BASE/settings.conf"
        echo "${MIFI_REQUIRE_PID:-manual}" >>"$MIFI_RUN/applied"
        echo 'output that should not reach the web API'
        ;;
    *) exit 2 ;;
esac
HELPER
cat >"$run/mifiweb" <<'PROBE'
#!/bin/sh
[ "$1" = ping ] || exit 2
printf '%s %s\n' "$2" "$3" >>"$MIFI_RUN/probes"
if [ -f "$MIFI_RUN/stop" ]; then rm -f "$MIFI_RUN/main.pid"; fi
grep -Fqx -e "$2" "$MIFI_RUN/reachable" || exit 1
echo 27
PROBE
cat >"$base/qformifi" <<'SUPERVISOR'
#!/bin/sh
while :; do sleep 1; done
SUPERVISOR
cat >"$tmp/ip" <<'ROUTES'
#!/bin/sh
cat "$MIFI_RUN/route"
ROUTES
chmod +x "$run/mifiweb" "$base/qformifi" "$tmp/ip"
export PATH="$tmp:$PATH"
echo bridge0 >"$run/lan"
echo 'default dev rmnet0' >"$run/route"
: >"$run/reachable"
: >"$run/probes"
nodes() {
    # SH can be 'busybox sh'.
    # shellcheck disable=SC2086
    $SH qformifi/nodes.sh "$@"
}
expect() {
    rc=0
    nodes "$2" >"$tmp/out" 2>"$tmp/error" || rc=$?
    if [ "$rc" != "$1" ]; then echo "unexpected $2 status $rc, expected $1" >&2; exit 1; fi
    [ ! -s "$tmp/out" ] && [ ! -s "$tmp/error" ] || { echo "unexpected $2 output" >&2; exit 1; }
}
ss='ss://aes-256-gcm:one%23two%20%E4%B8%AD%24%23@primary.example:1000'
backup='ss://chacha20-ietf-poly1305:backup@backup.example:1001'
other='ss://aes-256-gcm:other@primary.example:1000'
vless='vless://00112233-4455-6677-8899-aabbccddeeff@[2001:db8::1]:443?security=reality&flow=xtls-rprx-vision&sni=server.example&fp=chrome&pbk=AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA&sid=aabb'
origin() { printf '%s\n' "$ss" | sh "$base/update.sh" --parse >"$base/settings.conf"; }
origin
chmod 600 "$base/settings.conf"
cp "$base/settings.conf" "$tmp/start"
nodes current | sh "$base/update.sh" --parse >"$tmp/again"
cmp "$tmp/start" "$tmp/again"
# Reading the overview must not initialize a database or alter failover.
[ "$(nodes label)" = Original ] && [ ! -e "$base/nodes.db" ] || exit 1
printf 'auto\t0\n1\tOriginal\tss\t1\n' >"$tmp/list"
nodes list >"$tmp/result"
cmp "$tmp/list" "$tmp/result"
[ "$(stat -c %a "$base/nodes.db")" = 600 ]
printf '0\t北京 1\t%s\n' "$backup" | expect 0 put
printf '0\tIPv6\t%s\n' "$vless" | expect 0 put
printf '0\tDifferent\t%s\n' "$other" | expect 0 put
printf '2\t备用\t' | expect 0 put
printf '2\t备用\tss\t0\n3\tIPv6\txray\t0\n4\tDifferent\tss\t0\n' >"$tmp/spares"
nodes list >"$tmp/result"
tail -n +3 "$tmp/result" | sort >"$tmp/check"
cmp "$tmp/spares" "$tmp/check"
grep -Fq 'backup.example' "$tmp/result" && exit 1
printf '%s\n' '2001:db8::1' >"$run/reachable"
[ "$(printf 3 | nodes ping)" = 27 ]
grep -qx '2001:db8::1 443' "$run/probes"
printf '1\n' | expect 1 ping
nodes export >"$tmp/export"
nodes check <"$tmp/export"
for id in 1 2 3 4; do
    printf '%s\n' "$id" | nodes node >"$tmp/selected"
    awk -F '\t' -v id="$id" '$1==id {print $3}' "$tmp/export" >"$tmp/wanted"
    cmp "$tmp/wanted" "$tmp/selected"
done
for id in 0 01 -1 13 '../1'; do printf '%s\n' "$id" | expect 2 node; done
printf '1\n2\n' | expect 2 node
printf '12\n' | expect 5 node
printf '1\n' | nodes node | sh "$base/update.sh" --parse >"$tmp/again"
cmp "$tmp/start" "$tmp/again"
[ ! -d "$run/nodes.lock" ]
for id in 0 -1 +1 01 13 '1;exit' '../1'; do printf '%s\n' "$id" | expect 2 remove; done
printf '1\n2\n' | expect 2 use
printf '0\t \t%s\n' "$backup" | expect 2 put
printf '0\tnew\t%s\n' "$backup" | expect 2 put
printf '1\tbad\tss://broken\n' | expect 2 put
printf '1\tbad\000\t\n' | expect 2 put
printf '1\tbad\t\n0\tother\t\n' | expect 2 put
printf '12\tnone\t\n' | expect 5 put
printf '12\n' | expect 5 ping
printf '2\n' | expect 2 auto
printf 'auto\t1\n1\tNode\tss://bad\n' | expect 2 check
printf 'auto\t1\n1\tNode\tss://bad\n' | expect 2 import
printf 'auto\t1\n1\tNode\t%s\n1\tNode\t%s\n' "$backup" "$vless" | expect 2 import
printf 'auto\t0\n1\tNode\t%s\n2\tOther\t%s#ignored\n' "$backup" "$backup" | expect 2 import
printf 'auto\t1\n1\tNode\t%s\n2\tScript\t$(touch %s)\n' "$backup" "$tmp/executed" | expect 2 import
[ ! -e "$tmp/executed" ]
mkdir "$run.install"
printf 2 | expect 4 remove
rmdir "$run.install"
mkdir "$run/nodes.lock"
printf 2 | expect 4 use
rmdir "$run/nodes.lock"
mkdir "$run/snapshot.lock"
printf 2 | expect 4 remove
MIFI_SNAPSHOT=yes nodes check <"$tmp/export"
rmdir "$run/snapshot.lock"
cmp "$tmp/export" "$base/nodes.db"
printf 3 | expect 0 use
nodes current | sh "$base/update.sh" --parse >"$tmp/again"
cmp "$base/settings.conf" "$tmp/again"
nodes list | grep -q "^$(printf '3\tIPv6\txray\t1')$"
[ "$(nodes label)" = IPv6 ]
printf 3 | expect 0 remove
[ -z "$(nodes label)" ]
nodes list | grep -q IPv6 && exit 1
nodes import <"$tmp/export"
cmp "$tmp/export" "$base/nodes.db"
for id in 5 6 7 8 9 10 11 12; do
    printf '0\ttest-%s\tss://aes-128-gcm:x@example.org:%s\n' "$id" "$id" | expect 0 put
done
printf '0\tfull\t%s\n' "$ss" | expect 5 put
nodes import <"$tmp/export"
for rc in 1 3 8; do
    echo "$rc" >"$run/rc"
    printf '1\n' | expect "$rc" use
done
rm "$run/rc"
printf '1\n' | expect 0 use
cmp "$tmp/start" "$base/settings.conf"
printf '4\n' | expect 0 use
nodes list | grep -q "^$(printf '4\tDifferent\tss\t1')$"
# Same host and port as Original, but different credentials.
[ "$(nodes label)" = Different ]
printf '1\n' | expect 0 use
[ "$(nodes label)" = Original ]
rm -f "$run/applied"
: >"$run/probes"
"$base/qformifi" main &
pid=$!
echo "$pid" >"$run/main.pid"
# No probes while disabled, stopped, mid-update or on an unsaved profile.
nodes failover
printf '1\n' | expect 0 auto
rm "$run/main.pid"
nodes failover
echo "$pid" >"$run/main.pid"
mkdir "$run.install"
nodes failover
rmdir "$run.install"
printf 'default dev bridge0\ndefault dev rmnet0 linkdown\n' >"$run/route"
nodes failover
echo '::/0 via fe80::1 dev rmnet0' >"$run/route"
sed -i "s/^PASSWORD=.*/PASSWORD='manual'/" "$base/settings.conf"
nodes failover
[ ! -s "$run/probes" ]
origin
# No LTE / reachable alternate. No cross-engine or redundant probes.
nodes failover; nodes failover; nodes failover
[ ! -e "$run/applied" ]
[ "$(grep -c primary.example "$run/probes")" = 3 ]
[ "$(grep -c backup.example "$run/probes")" = 1 ]
if grep -q '2001:' "$run/probes"; then exit 1; fi
nodes failover; nodes failover
echo primary.example >"$run/reachable"
nodes failover
echo backup.example >"$run/reachable"
nodes failover; nodes failover
[ ! -e "$run/applied" ]
# A manual stop during a probe must win.
touch "$run/stop"
nodes failover
[ ! -e "$run/applied" ]
rm "$run/stop"
nodes failover
echo "$pid" >"$run/main.pid"
nodes failover; nodes failover
[ ! -e "$run/applied" ]
nodes failover
[ "$(cat "$run/applied")" = "$pid" ]
grep -q 'backup.example' "$base/settings.conf"
[ "$(nodes label)" = 备用 ]
echo primary.example >"$run/reachable"
nodes failover; nodes failover; nodes failover
[ "$(wc -l <"$run/applied")" = 1 ]
printf 0 | expect 0 auto
[ ! -e "$run/node.failures" ]
[ ! -e "$run.install" ] && [ ! -e "$run/nodes.lock" ]
echo "Node library and failover tests passed ($SH)"
