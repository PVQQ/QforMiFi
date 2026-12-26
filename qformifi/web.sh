#!/bin/sh
# Web management has an independent lifetime. Never tie it to proxy stop.
set -eu
umask 077
base=${MIFI_BASE:-/data/qformifi}
run=${MIFI_RUN:-/run/qformifi}
cd "$base"
[ ! -L "$base" ] && [ ! -L "$run" ] || exit 1
mkdir -p "$run"
binary=$run/mifiweb
live() {
    pid=$(cat "$run/web.pid" 2>/dev/null) || return 1
    case "$pid" in ''|*[!0-9]*) return 1 ;; esac
    tr '\000' ' ' 2>/dev/null <"/proc/$pid/cmdline" | grep -Fq -e "$binary serve "
}
stop_web() {
    if live; then
        kill "$pid" || return 1
        n=0
        while live; do
            n=$((n+1))
            [ "$n" -lt 15 ] || return 1
            sleep 1
        done
    fi
    rm -f "$run/web.pid" "$run/web.url" "$run/web.reload" "$run/web.lock"
}
unpack() {
    sum=$(md5sum <mifiweb.gz)
    if [ -x "$binary" ] && [ "$sum" = "$(cat "$run/web.sum" 2>/dev/null)" ]; then return 0; fi
    gzip -dc mifiweb.gz >"$binary.tmp" && chmod 700 "$binary.tmp" &&
        mv "$binary.tmp" "$binary" && echo "$sum" >"$run/web.sum" || exit 1
}
address() {
    lan=$(sed -n "s/^LAN='\([A-Za-z0-9_.-]*\)'.*/\1/p" settings.conf | tail -n 1)
    case "$lan" in ''|-*|lo|rmnet*|rev_rmnet*|wwan*|ppp*|lte*) return 1 ;; esac
    ip4=$(ip -4 addr show dev "$lan" 2>/dev/null | sed -n 's/^ *inet \([0-9.]*\).*/\1/p' | head -n 1)
    [ -n "$ip4" ]
}
show() {
    [ -s "$run/web.url" ] && live || { echo "Web: offline"; return 1; }
    printf 'QforMiFi Web: '
    cat "$run/web.url"
    if grep -q '^http://' "$run/web.url"; then
        echo 'HTTP is unencrypted. Use trusted Wi-Fi only. / HTTP 明文传输，仅限可信 Wi-Fi。'
    else
        "$binary" fingerprint "$ip4"
    fi
}
case "${1:-status}" in
    status) address && show; exit $? ;;
    stop) : >"$run/web.stop"; stop_web; exit 0 ;;
    off) : >.web.disabled; stop_web; exit 0 ;;
    http|https|reset|on)
        stop_web
        case "$1" in
            http) : >.web.http ;;
            https) rm -f .web.http ;;
        esac
        rm -f .web.disabled "$run/web.stop" ;;
    activate) [ ! -e .web.disabled ] || exit 0; rm -f "$run/web.stop" ;;
    boot|resume) [ ! -e .web.disabled ] && [ ! -e "$run/web.stop" ] || exit 0 ;;
    *) echo 'Usage: qformifi web [status|on|off|reset|http|https]'; exit 2 ;;
esac
if live; then
    if ! address || ! tr '\000' ' ' 2>/dev/null <"/proc/$pid/cmdline" | grep -Fq -e "$binary serve $ip4 $lan $run "; then
        stop_web
        address || exit 1
    else
        if [ "$(md5sum <mifiweb.gz)" != "$(cat "$run/web.sum" 2>/dev/null)" ]; then
            : >"$run/web.reload"
        fi
        show
        exit $?
    fi
fi
unpack
if [ "$1" = reset ] || [ ! -s .web.auth ]; then
    # Never send a first-use password to an unattended boot log.
    case "$1" in boot|resume) exit 1 ;; esac
    "$binary" reset
fi
case "$1" in
    boot|resume)
        until address; do
            [ ! -e .web.disabled ] && [ ! -e "$run/web.stop" ] && [ -e web.sh ] || exit 0
            sleep 5
        done
        [ ! -e .web.disabled ] && [ ! -e "$run/web.stop" ] || exit 0
        [ -f .web.http ] || "$binary" identity "$ip4" >/dev/null
        exec "$binary" serve "$ip4" "$lan" "$run" ;;
esac
address || exit 1
[ -f .web.http ] || "$binary" identity "$ip4" >/dev/null
rm -f "$run/web.url"
if command -v setsid >/dev/null; then
    setsid "$binary" serve "$ip4" "$lan" "$run" </dev/null >/dev/null 2>&1 &
else
    (trap '' HUP; exec "$binary" serve "$ip4" "$lan" "$run") </dev/null >/dev/null 2>&1 &
fi
n=0
while [ ! -s "$run/web.url" ]; do
    n=$((n+1))
    [ "$n" -lt 6 ] || exit 1
    sleep 1
done
show
