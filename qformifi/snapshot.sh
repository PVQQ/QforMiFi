#!/bin/sh
# Private side of the authenticated, encrypted backup transport. Plaintext is
# confined to private RAM files and pipes. Never publish this as a Web route.
set -eu
umask 077
export LC_ALL=C
base=${MIFI_BASE:-/data/qformifi}
run=${MIFI_RUN:-/run/qformifi}
cli=$base/qformifi
[ -d "$run" ] && [ -d "$base" ] && [ ! -L "$run" ] && [ ! -L "$base" ] || exit 7
case "${1:-}" in restore|export) ;; *) exit 2 ;; esac

# Serialize against the web manager, unattended failover and installation.
# Child operations retain their own short-lived locks.
work='' changed=no cross=no swapping=no
nodes() { sh "$base/nodes.sh" "$@"; }
valid_size() {
    case "$1" in ''|*[!0-9]*|0?*|???????*) return 1 ;; esac
    [ "$1" -le "$2" ]
}
bytes() { wc -c <"$1"; }

# Wire format: ASCII header and four exact-length fields, never file names,
# archives, shell source, startup settings or administrator credentials.
header() {
    printf 'QFM1 %s %s %s %s %s %s\n' "$nc" "$nb" "$policy" "$ipv6" "$np" "$nd"
}
capture() {
    nodes current >"$1/current"
    nodes export >"$1/db"
    "$cli" panel rules >"$1/frame"
    read -r _ policy ipv6 np nd <"$1/frame"
    nc=$(bytes "$1/current")
    nb=$(bytes "$1/db")
    header >"$1/header"
    tail -n +2 "$1/frame" >"$1/lists"
    [ "$(bytes "$1/lists")" -eq "$((np+nd))" ] || exit 7
    cat "$1/header" "$1/current" "$1/db" "$1/lists" >"$1/data"
    [ "$(bytes "$1/data")" -eq "$(($(bytes "$1/header")+nc+nb+np+nd))" ] || exit 1
}

# Slicing by bytes preserves UTF-8, comments, empty lists and a missing final
# newline. Explicit length checks catch short reads and no-space failures.
field() {
    if [ "$1" -eq 0 ]; then : >"$2"
    else tail -c "+$offset" "$dir/data" | head -c "$1" >"$2"; fi
    [ "$(bytes "$2")" -eq "$1" ] || exit 2
    offset=$((offset+$1))
}
validate() {
    dir=$1
    size=$(bytes "$dir/data")
    [ "$size" -le 196000 ] || exit 2
    tr -d '\000-\010\013\014\016-\037\177' <"$dir/data" >"$work/clean"
    cmp -s "$work/clean" "$dir/data" || exit 2
    head -c 96 "$dir/data" >"$work/prefix"
    read -r magic nc nb policy ipv6 np nd <"$work/prefix" || exit 2
    [ "$magic" = QFM1 ] || exit 2
    valid_size "$nc" 8193 && valid_size "$nb" 100000 &&
        valid_size "$np" 32768 && valid_size "$nd" 32768 || exit 2
    case "$policy" in direct|proxy) ;; *) exit 2 ;; esac
    case "$ipv6" in block|proxy|auto) ;; *) exit 2 ;; esac
    header >"$dir/header"
    head -n 1 "$work/prefix" | cmp -s "$dir/header" - || exit 2
    offset=$(bytes "$dir/header")
    [ "$size" -eq "$((offset+nc+nb+np+nd))" ] || exit 2
    offset=$((offset+1))
    field "$nc" "$dir/current"
    field "$nb" "$dir/db"
    field "$np" "$dir/proxy.txt"
    field "$nd" "$dir/direct.txt"
    awk 'NR!=1 || !/^(ss|vless):\/\// || /[[:cntrl:]]/ {exit 1}' "$dir/current" || exit 2
    [ "$(wc -l <"$dir/current")" -eq 1 ] || exit 2
    sh "$base/update.sh" --parse <"$dir/current" >/dev/null || exit 2
    nodes check <"$dir/db" || exit 2
    "$cli" validate-lists "$dir" >/dev/null || exit 2
    printf '%s %s %s %s\n' "$policy" "$ipv6" "$np" "$nd" >"$dir/routes"
    cat "$dir/proxy.txt" "$dir/direct.txt" >>"$dir/routes"
}

# Retain the old engine in RAM only for a cross-engine change. Recovery must
# work even if the new node or the mobile network is unavailable.
keep_engine() {
    grep -q '^ss://' "$old/current" && prior=ss || prior=xray
    grep -q '^ss://' "$next/current" && target=ss || target=xray
    [ "$prior" != "$target" ] || return 0
    bundle=$work/bundle
    mkdir -p "$bundle/qformifi"
    cp "$base/update.sh" "$bundle/install.sh"
    for file in qformifi panel.sh device.sh nodes.sh insights.sh snapshot.sh gfw.sh web.sh web-api.sh \
                mifiweb.gz LICENSE.mbedtls README.txt settings.conf proxy.txt direct.txt probe6.gz \
                LICENSE.musl LICENSE.domain-list-community sslocal.gz LICENSE.shadowsocks-rust \
                xray.gz LICENSE.Xray LICENSES.xray.gz; do
        [ ! -f "$base/$file" ] || cp "$base/$file" "$bundle/qformifi/"
    done
    if [ "$prior" = ss ]; then gzip -t "$bundle/qformifi/sslocal.gz"
    else gzip -t "$bundle/qformifi/xray.gz"; fi
    cross=yes
}

# Always obtain the destination revision after applying a node. The original
# snapshot revision has no authority on a different hotspot.
write_routes() {
    "$cli" panel rules >"$work/live" || return 1
    read -r revision _ <"$work/live" || return 1
    printf '%s ' "$revision" >"$work/save" || return 1
    cat "$1/routes" >>"$work/save" || return 1
    cmp -s "$work/save" "$work/live" && return 0
    "$cli" panel save <"$work/save" >/dev/null
}
running() {
    "$cli" panel status >"$work/status" || return 1
    awk -F= '/^running=[01]$/ {print $2; found=1; exit} END {if (!found) exit 1}' "$work/status"
}
restore_service() {
    live=$(running) || return 1
    if [ "$live" != "$was_running" ]; then
        if [ "$was_running" = 1 ]; then "$cli" start; else "$cli" stop; fi
    fi
}
rollback() {
    bad=0
    if [ "$swapping" = yes ]; then
        # A failed final start may have partially launched the new profile.
        if [ "$(running)" != 0 ]; then "$cli" stop || return 1; fi
        if ! nodes current >"$work/link" || ! cmp -s "$work/link" "$old/current"; then
            if [ "$cross" = yes ]; then
                sh "$bundle/install.sh" --local --stdin <"$old/current" || bad=1
            else
                sh "$base/update.sh" --node <"$old/current" || bad=1
            fi
        fi
        write_routes "$old" || bad=1
    fi
    if ! nodes export >"$work/db" || ! cmp -s "$work/db" "$old/db"; then
        nodes import <"$old/db" || bad=1
    fi
    # Never launch a mixed or incomplete profile after failed recovery.
    [ "$bad" = 0 ] && restore_service
}
finish() {
    rc=$?
    set +e
    trap - EXIT
    trap '' HUP INT
    trap : TERM PIPE
    if [ "$changed" = yes ]; then
        rollback </dev/null >/dev/null 2>&1 || rc=8
        [ "$rc" != 3 ] || rc=1
    fi
    if [ "$rc" != 8 ] && [ -n "$work" ]; then rm -rf "${work:?}"; fi
    rmdir "$run/snapshot.lock"
    exit "$rc"
}

mkdir "$run/snapshot.lock" 2>/dev/null || exit 4
trap finish EXIT
trap 'exit 1' HUP INT TERM PIPE
export MIFI_SNAPSHOT=yes
[ ! -d "$run.install" ] && [ ! -d "$run/nodes.lock" ] && [ ! -d "$run/lock" ] || exit 4
work=$(mktemp -d "$run/snapshot.XXXXXX")
old=$work/old next=$work/new
mkdir "$old" "$next"
if [ "$1" = restore ]; then
    head -c 196001 >"$next/data"
    validate "$next" 2>/dev/null
    # Backups keep user policy and lists, not a third-party feed. Check the
    # destination cache before stopping or replacing any part of the service.
    if head -n 1 "$next/proxy.txt" | grep -Eq '^# qfm gfw (direct|proxy)$'; then
        [ -r "$base/gfw.sh" ] || exit 11
        # shellcheck source=qformifi/gfw.sh
        . "$base/gfw.sh"
        gfw_unpack "$base/gfw.db" "$work/gfw.list" 2>/dev/null || exit 11
        rm -f "$work/gfw.list"
    fi
fi
capture "$old" 2>/dev/null
validate "$old" 2>/dev/null
if [ "$1" = export ]; then cat "$old/data"; exit 0; fi

was_running=$(running) || exit 7
keep_engine
changed=yes
if ! cmp -s "$old/current" "$next/current" || ! cmp -s "$old/routes" "$next/routes"; then
    # Do not expose a new node to the old policy, or launch a stopped proxy.
    # The snapshot-aware installer and panel only stage settings here.
    if [ "$was_running" = 1 ]; then "$cli" stop >/dev/null 2>&1; fi
    swapping=yes
    if ! cmp -s "$old/current" "$next/current"; then
        sh "$base/update.sh" --node <"$next/current" >/dev/null 2>&1
    fi
    write_routes "$next" 2>/dev/null
fi
nodes import <"$next/db" >/dev/null 2>&1
restore_service >/dev/null 2>&1
changed=no
