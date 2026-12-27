#!/bin/sh
# Sourced under the service lock. The read-only supervisor uses only the
# unpacker. A refresh is always a separate, authenticated user action.
# shellcheck disable=SC2154
gfw_info() {
    [ -f "$1" ] && [ ! -L "$1" ] || return 1
    header=$(head -c 24 "$1" | head -n 1) || return 1
    printf '%s\n' "$header" | grep -Eq '^[0-9]{4}-[0-9]{2}-[0-9]{2} [1-9][0-9]{3,4}$' || return 1
    gfw_count=$(printf '%s\n' "$header" | cut -d' ' -f2)
    # shellcheck disable=SC2034 # consumed by panel_status
    gfw_date=$(printf '%s\n' "$header" | cut -d' ' -f1)
    [ "$gfw_count" -le 45000 ]
}

# Never rewrite a file mapped by a running client. The enclosing directory
# belongs to the current validation, update or supervisor instance.
gfw_unpack() {
    gfw_info "$1" || return 1
    (ulimit -f 1536 && tail -n +2 "$1" | gzip -dc >"$2.new") &&
        [ "$(wc -c <"$2.new")" -le 786432 ] &&
        [ "$(wc -l <"$2.new")" -eq "$gfw_count" ] && mv -f "$2.new" "$2"
}

# Use the same executable as the manager even with the dashboard disabled.
# Never start a web listener or change the web password to get the DNS helper.
gfw_tool() {
    rm -f "$1" || return 1
    if [ -x "$run/mifiweb" ] && [ -s "$run/mifiweb" ] &&
        gzip -dc "$base/mifiweb.gz" | cmp -s - "$run/mifiweb"; then
        ln "$run/mifiweb" "$1" && return 0
    fi
    gzip -dc "$base/mifiweb.gz" >"$1" && chmod 700 "$1"
}

gfw_fetch() {
    # The usual hotspot path uses the small built-in TLS client. Respect an
    # explicit HTTPS proxy on managed networks via the system downloader.
    if [ -z "${https_proxy:-}${HTTPS_PROXY:-}${ALL_PROXY:-}${all_proxy:-}" ]; then
        sh "$base/update.sh" --gfw-roots | "$work/tool" gfw-fetch
        return
    fi
    # Do not follow redirects, fetch nested rule sets or use unverified TLS.
    feed=https://johnshall.github.io/Shadowrocket-ADBlock-Rules-Forever/sr_top500_banlist.conf
    if command -v curl >/dev/null; then
        if [ "$1" = bundled ]; then set -- --cacert "$work/roots"; else set --; fi
        curl -q -fsS --max-time 45 --connect-timeout 10 "$@" "$feed"
    elif command -v wget >/dev/null && wget --help 2>&1 | grep -q -e '--ca-certificate'; then
        if [ "$1" = bundled ]; then set -- "--ca-certificate=$work/roots"; else set --; fi
        wget --max-redirect=0 --timeout=15 --tries=1 -qO- "$@" "$feed"
    else
        return 1
    fi
}

gfw_download() {
    # BusyBox sh has no portable pipefail. Require BOTH successful HTTPS
    # completion and a complete, bounded parse including FINAL,direct.
    for roots in system bundled; do
        if [ "$roots" = bundled ]; then
            sh "$base/update.sh" --gfw-roots >"$work/roots" || return 1
        fi
        rm -f "$work/list" "$work/fetch"
        (rc=0; gfw_fetch "$roots" || rc=$?; echo "$rc" >"$work/fetch") |
            "$work/tool" gfw-build "$work/list" >"$work/meta" && parsed=yes || parsed=no
        case "$(cat "$work/fetch" 2>/dev/null)" in
            0) [ "$parsed" = yes ]; return ;;
            5|60|77) continue ;;
            *) return 1 ;;
        esac
    done
    return 1
}

gfw_finish() {
    rc=$?
    trap - EXIT
    trap '' HUP INT TERM
    if [ "$published" = yes ]; then
        if [ -f "$stage/old" ]; then
            mv -f "$stage/old" "$base/gfw.db" || rc=8
        else
            rm -f "$base/gfw.db" || rc=8
        fi
        if [ "$rc" != 8 ] && [ "$reloading" = yes ]; then (restart) >/dev/null 2>&1 || rc=8; fi
    fi
    if [ -n "$stage" ] && [ "$rc" != 8 ]; then rm -rf "$stage"; fi
    if [ -n "$work" ]; then rm -rf "$work"; fi
    rmdir "$run.install" 2>/dev/null
    unlock
    exit "$rc"
}

gfw_update() {
    mkdir "$run.install" 2>/dev/null || exit 4
    work='' stage='' published=no reloading=no
    trap gfw_finish EXIT
    trap 'exit 1' HUP INT TERM
    [ ! -d "$run/snapshot.lock" ] || exit 4
    [ ! -L "$base/gfw.db" ] || exit 7
    work=$(mktemp -d "$run/gfw.XXXXXX") || exit 1
    gfw_tool "$work/tool" && gfw_download || exit 1
    # A near-empty or malformed response must not silently disable routing.
    gfw_info "$work/meta" && "$work/tool" gfw-check "$work/list" "$gfw_count" || exit 1
    # Compare the canonical contents. gzip timestamps can differ between
    # downloads. An unchanged feed should neither write flash nor reconnect.
    if [ -f "$base/gfw.db" ] && head -n 1 "$base/gfw.db" | cmp -s "$work/meta" - &&
        gfw_unpack "$base/gfw.db" "$work/check" && cmp -s "$work/check" "$work/list"; then
        exit 0
    fi
    stage=$(mktemp -d "$base/.gfw.XXXXXX") || exit 1
    cat "$work/meta" >"$stage/new" && gzip -c <"$work/list" >>"$stage/new" || exit 1
    gfw_unpack "$stage/new" "$work/check" && cmp -s "$work/check" "$work/list" || exit 1
    rm -f "$work/check" "$work/tool" "$work/roots"
    if [ -f "$base/gfw.db" ]; then
        ln "$base/gfw.db" "$stage/old" || cp "$base/gfw.db" "$stage/old" || exit 1
    fi
    if gfw_mode "$base/proxy.txt" && running && ! cmp -s "$work/list" "$run/gfw.list"; then reloading=yes; fi
    rm -f "$work/list"
    published=yes
    mv -f "$stage/new" "$base/gfw.db" || exit 1
    if [ "$reloading" = yes ]; then (restart) >/dev/null 2>&1 || exit 1; fi
    published=no
    exit 0
}
