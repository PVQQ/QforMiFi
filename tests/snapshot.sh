#!/bin/sh
# Use the actual parser, node DB, list validator and list transaction. Replace
# service operations and engine installation. No privileges or network.
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "${tmp:?}"' EXIT
base=$tmp/base run=$tmp/run
mkdir "$base" "$run"
export MIFI_BASE=$base MIFI_RUN=$run
SH=${SH:-sh}
sed '/^main "\$@"/,$d' install.sh >"$base/update.sh"
cat >>"$base/update.sh" <<'SCRIPT'
case "$1" in
    --parse) read_link; exit "$?" ;;
    --local)
        [ "$2" = --stdin ] && [ -f "$(dirname "$0")/qformifi/$(cat "$MIFI_RUN/bundle").gz" ] || exit 1
        echo offline >>"$MIFI_RUN/events" ;;
    --node)
        echo switch >>"$MIFI_RUN/events"
        if [ -e "$MIFI_RUN/reject-switch" ]; then exit 1; fi ;;
    *) exit 2 ;;
esac
if [ "${MIFI_SNAPSHOT:-}" != yes ] || [ "$(cat "$MIFI_RUN/running")" != 0 ]; then
    touch "$MIFI_RUN/unsafe"
    exit 1
fi
read_link >"$MIFI_RUN/profile" || exit 2
sed -n '/^LAN=/p; /^DEFAULT=/p; /^IPV6=/p; /^DNS=/p' "$MIFI_BASE/settings.conf" >>"$MIFI_RUN/profile"
mv "$MIFI_RUN/profile" "$MIFI_BASE/settings.conf"
echo private
SCRIPT
cp qformifi/nodes.sh "$base/store.sh"
cat >"$base/nodes.sh" <<'SCRIPT'
if [ "$1" = import ]; then
    echo import >>"$MIFI_RUN/events"
    if [ -e "$MIFI_RUN/reject-store" ]; then
        echo private
        exit 1
    fi
fi
exec sh "$MIFI_BASE/store.sh" "$@"
SCRIPT
cp qformifi/panel.sh "$base/panel.sh"
cp qformifi/gfw.sh "$base/gfw.sh"
sed '/^\[ "\${1:-}" != version \]/,$d; /^\[ "\$(id -u)" = 0 \]/,$d' qformifi/qformifi >"$base/qformifi"
cat >>"$base/qformifi" <<'SCRIPT'
check() { load; check_lists; }
running() { [ "$(cat "$run/running")" = 1 ]; }
restart() { echo restart >>"$run/events"; }
unlock() { :; }
case "$1" in
    start)
        echo start >>"$run/events"
        echo 1 >"$run/running"
        if [ -e "$run/fail-start-once" ]; then rm "$run/fail-start-once"; exit 1; fi ;;
    stop)
        echo stop >>"$run/events"
        if [ -e "$run/reject-stop" ]; then exit 1; fi
        echo 0 >"$run/running" ;;
    validate-lists) base=$2; check_lists ;;
    panel)
        if [ "$2" = status ]; then
            echo "running=$(cat "$run/running")"
            echo 'server=private'
        else
            if [ "$2" = save ]; then
                echo save >>"$run/events"
                if running; then touch "$run/unsafe"; exit 1; fi
                if [ -e "$run/reject-save" ]; then exit 1; fi
            fi
            . "$base/panel.sh"
        fi ;;
    *) exit 2 ;;
esac
SCRIPT
chmod +x "$base/qformifi"
gzip -cn <"$base/qformifi" >"$base/sslocal.gz"
gzip -cn <"$base/qformifi" >"$base/xray.gz"
# shellcheck disable=SC2086
snapshot() { $SH qformifi/snapshot.sh "$@"; }
set_profile() {
    printf '%s\n' "$1" | sh "$base/update.sh" --parse >"$base/settings.conf"
    printf "LAN='%s'\nDEFAULT='%s'\nIPV6='%s'\nDNS='%s'\n" "$2" "$3" "$4" "$5" >>"$base/settings.conf"
    rm -f "$base/nodes.db"
}
attempt() {
    rc=0
    snapshot restore <"$1" >"$tmp/out" 2>"$tmp/err" || rc=$?
    [ "$rc" = "$2" ] || { echo "expected $2 got $rc from $1"; exit 1; }
    [ ! -s "$tmp/out" ] && [ ! -s "$tmp/err" ] || { echo 'unexpected restore output'; exit 1; }
    [ ! -e "$run/snapshot.lock" ] && [ ! -e "$run.install" ] && [ ! -e "$run/nodes.lock" ] || exit 1
    [ ! -e "$run/unsafe" ] || { echo 'unsafe operation on a live profile'; exit 1; }
}
events() {
    sequence=$(paste -sd' ' "$run/events")
    [ "$sequence" = "$1" ] || { echo "expected $1, got $sequence"; exit 1; }
    rm "$run/events"
}
compare() {
    snapshot export >"$tmp/latest"
    cmp "$tmp/latest" "$1"
    [ "$(cat "$run/running")" = "$2" ]
    grep -Fxq "LAN='bridge0'" "$base/settings.conf"
    grep -Fxq "DNS='1.1.1.1'" "$base/settings.conf"
    [ "$(cat "$base/admin")" = private ]
}
ss='ss://aes-256-gcm:example@primary.example:1000'
other='ss://aes-256-gcm:other@spare.example:2000'
xr='vless://00112233-4455-6677-8899-aabbccddeeff@[2001:db8::1]:443?security=reality&flow=xtls-rprx-vision&sni=server.example&fp=chrome&pbk=AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA&sid=aabb'
echo 0 >"$run/running"
echo private >"$base/admin"
set_profile "$other" br-lan proxy block 8.8.8.8
printf '# 备注\nexample.net' >"$base/proxy.txt"
: >"$base/direct.txt"
printf '0\t备用\t%s\n' "$ss" | sh "$base/nodes.sh" put
echo 1 | sh "$base/nodes.sh" auto
snapshot export >"$tmp/new"
if grep -aEq 'private|8[.]8[.]8[.]8|br-lan' "$tmp/new"; then exit 1; fi
mkdir "$run/snapshot.lock"
sh "$base/nodes.sh" failover
rc=0; sh "$base/nodes.sh" export >/dev/null || rc=$?
[ "$rc" = 4 ]
rmdir "$run/snapshot.lock"
set_profile "$xr" br-lan proxy block 8.8.8.8
snapshot export >"$tmp/cross"
set_profile "$ss" bridge0 direct auto 1.1.1.1
printf '# qfm gfw direct\n#|saved.test\n' >"$base/proxy.txt"
printf 'mobile.hotspot\nhotspot.webui\n#|saved.lan\n' >"$base/direct.txt"
snapshot export >"$tmp/gfw"
echo test.invalid >"$base/proxy.txt"
echo local.test >"$base/direct.txt"
snapshot export >"$tmp/old"
echo example.net >"$base/proxy.txt"
snapshot export >"$tmp/routes"
echo test.invalid >"$base/proxy.txt"
# Missing GFW cache must leave a running target untouched.
echo 1 >"$run/running"
attempt "$tmp/gfw" 11
[ ! -e "$run/events" ]
echo 0 >"$run/running"
# Invalid backups must not change state or even attempt a switch.
head -c 15 "$tmp/new" >"$tmp/short"
{ cat "$tmp/new"; printf x; } >"$tmp/extra"
sed '1s/^QFM1/QFM0/' "$tmp/new" >"$tmp/version"
sed 's/example[.]net/example%net/' "$tmp/new" >"$tmp/badlist"
sed 's/auto/ator/' "$tmp/new" >"$tmp/baddb"
sed '1s/ proxy / extra /' "$tmp/new" >"$tmp/badmode"
sed '2s/^ss:/xx:/' "$tmp/new" >"$tmp/badlink"
head -c 196001 /dev/zero >"$tmp/large"
{ head -c 32 "$tmp/new"; printf '\000'; tail -c +34 "$tmp/new"; } >"$tmp/zero"
for f in short extra version badlist baddb badmode badlink large zero; do attempt "$tmp/$f" 2; done
[ ! -e "$run/events" ]
for lock in "$run/lock" "$run/nodes.lock" "$run.install"; do
    mkdir "$lock"
    rc=0; snapshot export >/dev/null || rc=$?
    [ "$rc" = 4 ]
    rmdir "$lock"
done
compare "$tmp/old" 0
# Preserve a stopped destination. Restoring a different model's backup must
# leave the destination's own LAN, DNS and administrator settings intact.
attempt "$tmp/new" 0
events 'switch save import'
compare "$tmp/new" 0
echo 1 >"$run/running"
attempt "$tmp/old" 0
events 'stop switch save import start'
compare "$tmp/old" 1
attempt "$tmp/routes" 0
events 'stop save import start'
compare "$tmp/routes" 1
attempt "$tmp/routes" 0
events import
attempt "$tmp/old" 0
events 'stop save import start'
for failure in stop switch save store; do
    touch "$run/reject-$failure"
    attempt "$tmp/new" 1
    rm "$run/reject-$failure"
    compare "$tmp/old" 1
done
rm "$run/events"
# Startup can fail after launching a process. Stop it before reverting
# any individual field, then start only after the old DB has been restored.
touch "$run/fail-start-once"
attempt "$tmp/new" 1
events 'stop switch save import start stop switch save import start'
compare "$tmp/old" 1
# A failure after a cross-engine change must recover without another download.
echo sslocal >"$run/bundle"
touch "$run/reject-store"
attempt "$tmp/cross" 1
events 'stop switch save import offline save start'
compare "$tmp/old" 1
rm "$run/reject-store"
attempt "$tmp/cross" 0
events 'stop switch save import start'
compare "$tmp/cross" 1
echo xray >"$run/bundle"
touch "$run/reject-store"
attempt "$tmp/old" 1
events 'stop switch save import offline save start'
compare "$tmp/cross" 1
[ -z "$(find "$run" -name 'snapshot.*')" ]
# Force the previous engine's recovery to fail. Keep a private recovery set.
sed -i '/^    --local)/a\        exit 1' "$base/update.sh"
attempt "$tmp/old" 8
[ "$(cat "$run/running")" = 0 ]
test -f "$run"/snapshot.*/old/data
cmp "$tmp/cross" "$run"/snapshot.*/old/data
echo "Snapshot tests passed: $SH"
