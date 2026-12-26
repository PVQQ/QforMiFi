#!/bin/sh
# Run the Web supervisor against a synthetic LAN and a sleeping fake daemon.
# Neither fixture opens a socket or reads the host's network configuration.
set -eu
umask 077
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
base=$tmp/base run=$tmp/run
SH=${SH:-sh}
export MIFI_BASE=$base MIFI_RUN=$run
mkdir "$base" "$run"
cp qformifi/web.sh "$base/web.sh"
worker=''
cleanup() {
    trap - EXIT
    set +e
    if [ -n "$worker" ]; then kill "$worker" 2>/dev/null; wait "$worker" 2>/dev/null; fi
    if [ -f "$base/pids" ]; then
        while read -r pid; do
            if [ -f "/proc/$pid/cmdline" ] &&
                tr '\000' ' ' 2>/dev/null <"/proc/$pid/cmdline" | grep -Fq -e "$run/mifiweb serve "; then
                kill "$pid" 2>/dev/null
            fi
        done <"$base/pids"
    fi
    rm -rf "${tmp:?}"
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM

# A shell function takes precedence even if ash has a built-in ip applet.
# Keep the boot waiter asleep until the test has changed the stop marker.
cat >"$tmp/fixture" <<'FIXTURE'
ip() {
    [ "$#" = 5 ] && [ "$1 $2 $3 $4" = "-4 addr show dev" ] || return 1
    awk -v lan="$5" '$1==lan {print "    inet " $2 "/24 scope global " lan}' "$MIFI_BASE/interfaces"
}
sleep() {
    if [ "$1" = 5 ]; then
        echo waiting >"$MIFI_RUN/waiting"
        while [ ! -f "$MIFI_RUN/release" ]; do /bin/sleep 0.05; done
    else
        /bin/sleep 0.1
    fi
}
. "$MIFI_BASE/web.sh"
FIXTURE
# shellcheck disable=SC2086
web() { timeout 8 $SH "$tmp/fixture" "$@"; }
lan() { printf "LAN='%s'\n" "$1" >"$base/settings.conf"; }
no_password() {
    if grep -Fq 'mock-password' "$1"; then echo 'unattended password output'; exit 1; fi
}
offline() {
    [ ! -e "$run/web.pid" ] && [ ! -e "$run/web.url" ] || exit 1
}
online() {
    web status >"$tmp/status"
    no_password "$tmp/status"
    grep -Fxq "QforMiFi Web: https://$1:8443/" "$tmp/status"
    grep -Fxq "Certificate SHA-256: mock-fingerprint" "$tmp/status"
    pid=$(cat "$run/web.pid")
    tr '\000' ' ' <"/proc/$pid/cmdline" | grep -Fq -e "$run/mifiweb serve $1 $2 $run "
}
wait_file() {
    n=0
    until [ -s "$1" ]; do
        n=$((n + 1))
        [ "$n" -lt 100 ] || { echo 'timed out waiting for fixture'; exit 1; }
        /bin/sleep 0.05
    done
}

gzip -cn >"$base/mifiweb.gz" <<'DAEMON'
#!/bin/sh
set -eu
case "$1" in
    reset)
        echo "mock-password-$$" >.web.auth
        cat .web.auth ;;
    identity) echo "$2" >.web.identity ;;
    fingerprint)
        [ "$2" = "$(cat .web.identity)" ]
        echo 'Certificate SHA-256: mock-fingerprint' ;;
    serve)
        [ "$2" = "$(cat .web.identity)" ] && [ "$4" = "$MIFI_RUN" ] && [ -s .web.auth ] || exit 1
        echo "$$" >>pids
        trap 'echo "stop $2 $3" >>events; exit 0' TERM INT
        echo "serve $2 $3" >>events
        echo "$$" >"$4/web.pid"
        if [ -f .web.http ]; then echo "http://$2:8080/"
        else echo "https://$2:8443/"; fi >"$4/web.url"
        while [ -d "$4" ]; do /bin/sleep 0.05; done ;;
    *) exit 2 ;;
esac
DAEMON
lan br0
printf 'br0 192.168.8.1\nbr-alt 192.168.8.1\nbr-lan 192.168.70.1\n' >"$base/interfaces"

# A first boot without credentials must not mint or print any password.
for action in boot resume; do
    rc=0; web "$action" >>"$tmp/boot.log" 2>&1 || rc=$?
    [ "$rc" = 1 ] && [ ! -e "$base/.web.auth" ] || exit 1
    offline
done
no_password "$tmp/boot.log"
web activate >"$tmp/interactive"
grep -q '^mock-password-' "$tmp/interactive"
cp "$base/.web.auth" "$tmp/auth"
online 192.168.8.1 br0
first=$(cat "$run/web.pid")
web activate >"$tmp/repeat"
no_password "$tmp/repeat"
[ "$first" = "$(cat "$run/web.pid")" ]

# A new interface can reuse the same gateway address. Also test a change
# of both interface and address while the old LAN is still up, then an
# address change alone. None may retain the previous listener.
lan br-alt
web activate >"$tmp/switch"
online 192.168.8.1 br-alt
[ "$first" != "$(cat "$run/web.pid")" ]
lan br-lan
web activate >"$tmp/switch"
no_password "$tmp/switch"
online 192.168.70.1 br-lan
printf 'br0 192.168.8.1\nbr-lan 192.168.71.1\n' >"$base/interfaces"
web activate >"$tmp/switch"
online 192.168.71.1 br-lan
cat >"$tmp/expected" <<'EVENTS'
serve 192.168.8.1 br0
stop 192.168.8.1 br0
serve 192.168.8.1 br-alt
stop 192.168.8.1 br-alt
serve 192.168.70.1 br-lan
stop 192.168.70.1 br-lan
serve 192.168.71.1 br-lan
EVENTS
cmp "$tmp/expected" "$base/events"
cmp "$tmp/auth" "$base/.web.auth"

# Off persists across a restart with a completely clean RAM directory.
web off
offline
[ -f "$base/.web.disabled" ]
rm -rf "${run:?}"; mkdir "$run"
for action in boot resume activate; do
    web "$action" >>"$tmp/boot.log" 2>&1
    offline
done
web on >"$tmp/on"
no_password "$tmp/on"
online 192.168.71.1 br-lan
cmp "$tmp/auth" "$base/.web.auth"
web stop
offline
for invalid in lo rmnet_data0 wwan0; do
    lan "$invalid"
    printf '%s 192.168.9.1\n' "$invalid" >"$base/interfaces"
    rc=0; web activate >"$tmp/invalid" 2>&1 || rc=$?
    [ "$rc" = 1 ]
    offline
done

# The address arrives immediately after stop. The previously waiting boot
# process must not revive the daemon, even though its interface is now ready.
lan br0
rm -rf "${run:?}"; mkdir "$run"
: >"$base/interfaces"
cp "$base/events" "$tmp/before"
# shellcheck disable=SC2086
timeout 10 $SH "$tmp/fixture" boot >>"$tmp/boot.log" 2>&1 &
worker=$!
wait_file "$run/waiting"
web stop
echo 'br0 192.168.8.1' >"$base/interfaces"
: >"$run/release"
wait "$worker"
worker=''
web resume >>"$tmp/boot.log" 2>&1
offline
cmp "$tmp/before" "$base/events"

# A temporary stop does not persist across boot. Explicit reset alone
# rotates the existing password and reports it to the caller.
rm -rf "${run:?}"; mkdir "$run"
# shellcheck disable=SC2086
timeout 10 $SH "$tmp/fixture" boot >>"$tmp/boot.log" 2>&1 &
worker=$!
wait_file "$run/web.url"
online 192.168.8.1 br0
web stop
wait "$worker"
worker=''
offline
no_password "$tmp/boot.log"
cmp "$tmp/auth" "$base/.web.auth"
web reset >"$tmp/reset"
grep -q '^mock-password-' "$tmp/reset"
if cmp -s "$tmp/auth" "$base/.web.auth"; then exit 1; fi
online 192.168.8.1 br0
web stop
offline
web http >"$tmp/http"
grep -Fxq 'QforMiFi Web: http://192.168.8.1:8080/' "$tmp/http"
! grep -q 'Certificate' "$tmp/http" || exit 1
web stop
web activate >"$tmp/again"
grep -Fq 'http://192.168.8.1:8080/' "$tmp/again"
web https >"$tmp/secure"
online 192.168.8.1 br0
web stop
echo "Web supervisor tests passed: $SH"
