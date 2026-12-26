#!/bin/sh
# QforMiFi installer for a computer on hotspot Wi-Fi or a local root shell.
# MIFI_MODEL, MIFI_HOST, MIFI_LAN and MIFI_BOOT are optional overrides.
# sh install.sh [--local] [--check] [--stdin | 'ss://...' | 'vless://...']

url=https://github.com/PVQQ/QforMiFi/releases/download/v1.2.0
case "${MIFI_MODEL:-}" in
    turbo2) gateway=hotspot.webui ;;
    a10) gateway=mobile.hotspot ;;
    *) gateway=192.168.0.1 ;;
esac
host=${MIFI_HOST:-${T9_HOST:-$gateway}}

say() { echo "QforMiFi: $*"; }
die() { say "ERROR: $*" >&2; exit 1; }

# Only emit settings after validating the complete link. Errors must not echo
# the link, password, or a partially decoded set of credentials.
read_link() {
    LC_ALL=C awk '
        function fail(why) { print why; bad = 1; exit 1 }
        function hex(c) { return index("0123456789abcdef", tolower(c)) - 1 }
        function percent(s,    out, i, v) {
            out = ""
            while ((i = index(s, "%")) > 0) {
                if (substr(s, i + 1, 2) !~ /^[0-9A-Fa-f][0-9A-Fa-f]$/) fail("the link is damaged")
                v = hex(substr(s, i + 1, 1)) * 16 + hex(substr(s, i + 2, 1))
                if (v < 32 || v == 127) fail("the link is damaged")
                out = out substr(s, 1, i - 1) sprintf("%c", v)
                s = substr(s, i + 3)
            }
            return out s
        }
        function base64(s,    out, i, n, v, unit) {
            gsub(/-/, "+", s); gsub(/_/, "/", s); sub(/=+$/, "", s)
            # v holds the bits not used yet, and unit is 2 to the number of them.
            # Some builds of BusyBox awk cannot do powers.
            out = ""; v = 0; unit = 1
            for (i = 1; i <= length(s); i++) {
                n = index("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/", substr(s, i, 1)) - 1
                if (n < 0) fail("the link is damaged")
                v = v * 64 + n; unit *= 64
                if (unit >= 256) {
                    unit /= 256
                    out = out sprintf("%c", int(v / unit))
                    v = v % unit
                }
            }
            return out
        }
        function last(s, c,    i) { for (i = length(s); i > 0; i--) if (substr(s, i, 1) == c) return i; return 0 }
        function hostname(s,    a, n, i) {
            if (s == "" || length(s) > 253 || s ~ /[^A-Za-z0-9.-]/) return 0
            n = split(s, a, "[.]")
            for (i = 1; i <= n; i++)
                if (a[i] == "" || length(a[i]) > 63 || a[i] ~ /^-|-$/) return 0
            return 1
        }
        function vless(s,    opt, i, j, n, k, v, field, part) {
            sub(/#.*/, "", s)
            i = index(s, "?")
            if (!i || s ~ /[[:space:]]/) fail("invalid VLESS link")
            n = split(substr(s, i + 1), field, "&")
            s = substr(s, 1, i - 1)
            for (j = 1; j <= n; j++) {
                i = index(field[j], "=")
                if (!i) fail("invalid VLESS option")
                k = percent(substr(field[j], 1, i - 1))
                v = percent(substr(field[j], i + 1))
                if (k in opt) fail("duplicate VLESS option")
                if (k !~ /^(type|encryption|security|flow|sni|fp|pbk|sid|spx|headerType)$/)
                    fail("unsupported VLESS option")
                opt[k] = v
            }
            if (opt["security"] != "reality" || opt["flow"] != "xtls-rprx-vision" ||
                opt["type"] !~ /^(tcp|raw)?$/ || opt["encryption"] !~ /^(none)?$/ ||
                opt["headerType"] !~ /^(none)?$/ || opt["spx"] !~ /^\/?$/)
                fail("use VLESS over raw TCP with REALITY and xtls-rprx-vision")
            sub(/\/$/, "", s)
            i = index(s, "@")
            password = tolower(percent(substr(s, 1, i - 1)))
            if (password ~ /[^0-9a-f-]/ || split(password, part, "-") != 5 ||
                length(part[1]) != 8 || length(part[2]) != 4 || length(part[3]) != 4 ||
                length(part[4]) != 4 || length(part[5]) != 12) fail("invalid VLESS UUID")
            s = substr(s, i + 1)
            i = last(s, ":")
            server = substr(s, 1, i - 1)
            port = substr(s, i + 1)
            if (server ~ /^\[[0-9A-Fa-f:.]+\]$/ && index(server, ":"))
                server = substr(server, 2, length(server) - 2)
            else if (!hostname(server)) fail("invalid VLESS server")
            if (port !~ /^[0-9]+$/ || port + 0 < 1 || port + 0 > 65535) fail("invalid VLESS port")
            method = "vless"
            sni = opt["sni"]; pbk = opt["pbk"]; sid = tolower(opt["sid"])
            fp = opt["fp"] == "" ? "chrome" : tolower(opt["fp"])
            if (!hostname(sni) || sni ~ /^[0-9.]+$/) fail("invalid REALITY server name")
            # Unpadded Base64url for 32 bytes has two unused low bits.
            if (length(pbk) != 43 || pbk ~ /[^A-Za-z0-9_-]/ || pbk !~ /[AEIMQUYcgkosw048]$/)
                fail("invalid REALITY public key")
            if (length(sid) > 16 || length(sid) % 2 || sid ~ /[^0-9a-f]/) fail("invalid REALITY short ID")
            if (fp !~ /^(chrome|firefox|safari|random)$/)
                fail("unsupported REALITY fingerprint")
        }
        NR > 1 { fail("expected one server link") }
        NR == 1 {
            sub(/^[ \t]+/, ""); sub(/[ \t\r]+$/, "")
            if (substr($0, 1, 8) == "vless://") { vless(substr($0, 9)); next }
            gsub(/[ \t\r]/, "")
            if (substr($0, 1, 5) != "ss://") fail("the link must start with ss:// or vless://")
            s = substr($0, 6)
            sub(/#.*/, "", s)
            if ((i = index(s, "?")) > 0) {
                n = split(substr(s, i + 1), option, "&")
                for (j = 1; j <= n; j++)
                    if (option[j] ~ /^(v2ray-)?plugin=./ || option[j] ~ /^(type|security|headerType)=./ && option[j] !~ /=(tcp|raw|none)$/)
                        fail("only plain Shadowsocks is supported, without a plugin, TLS or other transport")
                s = substr(s, 1, i - 1)
            }
            sub(/\/$/, "", s)
            if (last(s, "@") == 0) s = base64(percent(s))
            else {
                i = last(s, "@")
                user = percent(substr(s, 1, i - 1))
                if (index(user, ":") == 0) user = base64(user)
                s = user substr(s, i)
            }
            i = last(s, "@"); user = substr(s, 1, i - 1); s = substr(s, i + 1)
            i = last(s, ":"); server = substr(s, 1, i - 1); port = substr(s, i + 1)
            if (server ~ /^\[.*\]$/) server = substr(server, 2, length(server) - 2)
            i = index(user, ":"); method = tolower(substr(user, 1, i - 1)); password = substr(user, i + 1)
            if (method == "chacha20-poly1305") method = "chacha20-ietf-poly1305"   # 3x-ui offers both names
            if (server !~ /^[A-Za-z0-9.:-]+$/ || port !~ /^[0-9]+$/ || port + 0 < 1 || port + 0 > 65535 || method == "" || password == "")
                fail("the link is incomplete or damaged")
            if (method !~ /^(aes-(128|256)-gcm|chacha20-ietf-poly1305|2022-blake3-(aes-(128|256)-gcm|chacha20-poly1305))$/)
                fail("the encryption method is not supported. Use chacha20-ietf-poly1305.")
            if (password ~ /[\047\001-\037]/) fail("the password contains a character that is not supported")
        }
        END {
            if (bad) exit 1
            if (!NR) { print "no link"; exit 1 }
            print "SERVER=\047" server "\047"
            print "PORT=\047" port + 0 "\047"
            print "METHOD=\047" method "\047"
            print "PASSWORD=\047" password "\047"
            if (method == "vless") {
                print "SNI=\047" sni "\047"
                print "PUBLIC_KEY=\047" pbk "\047"
                print "SHORT_ID=\047" sid "\047"
                print "FINGERPRINT=\047" fp "\047"
            }
        }'
}

fetch() {
    if command -v curl >/dev/null; then curl -fsSL "$url/$1"; else wget -qO- "$url/$1"; fi
}

# Read only the entry for the archive. Do not let a manifest choose local paths.
verify() {
    expected=$(awk '$2 == "QforMiFi.tar.gz" && NF == 2 {print $1}' "$tmp/SHA256SUMS")
    case "$expected" in *[!0-9a-f]*) return 1 ;; esac
    [ "${#expected}" = 64 ] || return 1
    if command -v sha256sum >/dev/null; then
        actual=$(sha256sum <"$tmp/src.tgz") || return 1
    elif command -v shasum >/dev/null; then
        actual=$(shasum -a 256 <"$tmp/src.tgz") || return 1
    else
        die "need sha256sum or shasum"
    fi
    [ "${actual%% *}" = "$expected" ]
}

# Runs on the hotspot, from the unpacked package. An update keeps the lists, and the
# settings that are not in the link. If it fails, the previous version comes back.
setup() {
    cat <<'EOF'
set -e
umask 077
PATH=/usr/sbin:/usr/bin:/sbin:/bin
export PATH
base=/data/qfort9 init=/etc/init.d/qfort9 pid=/run/qfort9/main.pid
if [ -d /data/t9proxy ]; then
    echo "Remove the older t9proxy first: /data/t9proxy/t9proxy uninstall; rm -r /data/t9proxy"
    exit 1
fi
cd "$(dirname "$0")/qfort9"
log=${PWD%/*}/log old=${PWD%/*}/old

# The request is data, never a shell script. Recheck everything on target.
. ./device.sh
{
    read -r requested_model
    read -r requested_lan
    read -r boot
    read -r action
} <request
rm request
mkdir /run/qfort9.install 2>/dev/null || reject "Another installer is active. If it was interrupted, reboot and retry."
trap 'rmdir /run/qfort9.install' EXIT
trap 'exit 1' HUP INT TERM
configure_device
# Prepare and check everything before touching /data.
gzip -t probe6.gz
if [ -s $base/settings.conf ]; then cp $base/settings.conf settings.conf; fi
for f in direct.txt proxy.txt; do
    if [ -f $base/$f ]; then cp $base/$f $f; fi
done
if [ -s $base/settings.conf ]; then
    # Do not rewrite comments or formatting when the interface stays the same.
    if [ "$lan" != "$saved_lan" ]; then echo "LAN='$lan'" >>server.new; fi
else
    echo "LAN='$lan'" >>server.new
fi
if [ ! -s $base/settings.conf ] && ! grep -q '^SERVER=' server.new; then
    [ "$action" = check ] || reject "The first install needs your ss:// or vless:// link."
    printf "%s\n" "SERVER='192.0.2.1'" "PASSWORD='probe'" >>server.new
fi
if [ -f server.new ]; then
    awk '{ key = $0; sub(/=.*/, "", key) }
         NR == FNR { new[key] = $0; next }
         key in new { if (!done[key]++) print new[key]; next }
         "METHOD" in new && key ~ /^(SNI|PUBLIC_KEY|SHORT_ID|FINGERPRINT)$/ { next }
         { print }
         END { for (key in new) if (!done[key]) print new[key] }' server.new settings.conf >settings.new
    mv settings.new settings.conf
    rm server.new
fi

# An update without a link can select the engine only after it has read the
# installed profile. Keep the other engine out of persistent storage.
if awk -F= '/^METHOD=/ { m=$2; gsub(/[\047"\r]/, "", m); sub(/[ \t].*$/, "", m) }
        END { exit m != "vless" }' settings.conf; then
    engine=xray
    unused='sslocal.gz LICENSE.shadowsocks-rust'
    [ -s LICENSE.Xray ] && gzip -t LICENSES.xray.gz || reject "Missing Xray licenses."
else
    engine=sslocal
    unused='xray.gz LICENSE.Xray LICENSES.xray.gz'
    [ -s LICENSE.shadowsocks-rust ] || reject "Missing Shadowsocks license."
fi
rm -f $unused
gzip -t "$engine.gz"

# Account for the selected files and recoverable space before touching live
# files. Allow for filesystem blocks and one small temporary staging file.
free_kb=$(df -k /data | awk 'END {if (NF >= 4) print $(NF-2)}')
case "$free_kb" in ''|*[!0-9]*) reject "Cannot check /data capacity." ;; esac
if [ ! -d "$base" ] && [ "$engine" = sslocal ] && [ "$free_kb" -lt 5120 ]; then
    reject "Need 5 MiB free in /data on first install."
fi
need_kb=64
for f in *; do
    [ -f "$f" ] || continue
    if cmp -s "$f" "$base/$f"; then continue; fi
    bytes=$(wc -c <"$f")
    need_kb=$((need_kb + (bytes + 4095) / 4096 * 4))
done
for f in sslocal.gz xray.gz; do
    if [ -f "$base/$f" ] && ! cmp -s "$f" "$base/$f"; then
        used=$(du -k "$base/$f" | awk 'NR==1 {print $1}')
        case "$used" in ''|*[!0-9]*) reject "Cannot check installed engine size." ;; esac
        free_kb=$((free_kb + used))
    fi
done
[ "$free_kb" -ge "$need_kb" ] || reject "Insufficient /data space for $engine. Need $need_kb KiB, have $free_kb KiB including the old engine."

if ! T9_BASE=$PWD MIFI_EXPECT_LAN=$lan sh ./qfort9 probe >$log 2>&1; then cat $log; exit 1; fi
if [ "$action" = check ]; then echo "QforMiFi: preflight passed"; exit 0; fi

# Keep a copy of the current version and its state.
if [ -d $base ]; then
    mkdir "$old"
    cp -R $base "$old"/base
    if [ -f $init ]; then cp -p $init "$old"/init; fi
elif [ -e "$init" ]; then
    reject "An old startup entry exists without its installation. Check $init first."
fi
main=$(cat $pid 2>/dev/null) || :
running=$($base/qfort9 status 2>/dev/null | grep '^service: *running') || :


# The running proxy uses a copy in memory. Free the space for its replacement
# only after a complete backup exists, also when restoring a failed update.
put() {
    mkdir -p $base
    for f in sslocal.gz xray.gz; do
        if [ -f "$f" ] && ! cmp -s "$f" "$base/$f"; then rm -f "$base/$f" || return 1; fi
    done
    for f in *; do
        [ -f "$f" ] || continue
        if cmp -s "$f" "$base/$f"; then continue; fi
        pending=$(mktemp "$base/.stage.XXXXXX") || return 1
        cp "$f" "$pending" || return 1
        case "$f" in qfort9|qformifi) chmod 755 "$pending" || return 1 ;; esac
        sync && mv "$pending" "$base/$f" || return 1
        pending=''
    done
    chmod 755 $base/qfort9 || return 1
    if [ -f "$base/qformifi" ]; then chmod 755 "$base/qformifi"; fi
}

# Go back to the version, the service and the start at boot from before.
put_back() {
    bad=''
    # A proxy that was just started needs a moment to write its number.
    sleep 2
    if [ "$(cat $pid 2>/dev/null)" != "$main" ]; then $base/qfort9 stop; fi
    for f in *; do
        [ ! -f "$f" ] || [ -e "$old/base/$f" ] || rm -f "$base/$f"
    done
    # An older updater cannot clean up a client it has never shipped.
    for client in sslocal xray; do
        if [ ! -f "$old/base/$client.gz" ] && [ -f "$client.gz" ]; then
            rm -f "/run/qfort9/$client" "/run/qfort9/$client.sum" "/run/qfort9/$client.new"
        fi
    done
    cd "$old"/base && put || bad=1
    # "check" unpacks the previous engine, also if the proxy never stopped.
    if [ -n "$running" ]; then $base/qfort9 check && $base/qfort9 start || bad=1; fi
    if [ -f "$old"/init ]; then
        cp -p "$old"/init $init && update-rc.d qfort9 defaults >/dev/null || bad=1
    elif [ -f $init ]; then
        rm -f $init
        update-rc.d qfort9 remove >/dev/null 2>&1
    fi
    if [ -n "$bad" ]; then echo "Not everything could be put back. Run the installer again."
    else echo "The previous version is back."; fi
}

finish() {
    result=$?
    set +e
    trap - EXIT
    # A second Ctrl-C must not stop this. The proxy needs TERM later, so do not ignore it.
    trap '' HUP INT
    trap : TERM
    if [ -n "${pending:-}" ]; then rm -f "$pending"; pending=''; fi
    cat $log
    # 3 means that it works, but could not be set to start at boot.
    if [ $result != 0 ] && [ $result != 3 ]; then
        if [ -d "$old" ]; then
            (echo "This did not work. Putting the previous version back.")
            put_back </dev/null >$log 2>&1
            cat $log
        elif [ -d "$base" ]; then
            # Fresh install. No previous files or startup entry existed.
            if [ -x "$base/qfort9" ]; then
                sleep 2
                "$base/qfort9" uninstall </dev/null >$log 2>&1
            fi
            for f in *; do [ ! -f "$f" ] || rm -f "$base/$f"; done
            rmdir "$base" 2>/dev/null
        fi
    fi
    if [ -n "${pending:-}" ]; then rm -f "$pending"; fi
    rmdir /run/qfort9.install
    exit $result
}

# The messages go to a file until the end, so a lost connection cannot stop this.
echo "Starting the proxy. This takes about 20 seconds."
trap finish EXIT
for f in $unused; do rm -f "$base/$f"; done
put 2>$log
$base/qfort9 install </dev/null >>$log 2>&1
EOF
}

# Unpacks the package on the hotspot and runs the setup. Keep it short: old SSH
# servers refuse commands over 1024 bytes.
unpack='umask 077; new=$(mktemp -d /run/qfort9.XXXXXX) || exit 1
tar -xf - -C $new && sh $new/setup
result=$?; rm -rf $new; exit $result'

main() {
    here='' action=install
    if [ "${1:-}" = --local ]; then here=1; shift; fi
    if [ "${1:-}" = --check ]; then action=check; shift; fi
    [ "$#" -le 1 ] || die "usage: sh install.sh [--local] [--check] [--stdin | LINK]"
    link=${1:-}
    case "$link" in
        --update)
            [ "$action" = install ] || die "cannot combine --check with --update"
            url=https://github.com/PVQQ/QforMiFi/releases/latest/download; link=''; here=1 ;;
        --keep) link='' ;;
        --stdin) link=''
                 IFS= read -r link || [ -n "$link" ] || die "could not read a link from stdin"
                 [ -n "$link" ] || die "empty link" ;;
        -*) die "unknown option" ;;
    esac
    if [ "$action" = check ] && [ -z "$link" ]; then
        case "${MIFI_ENGINE:-}" in
            '') ;;
            ss) link='ss://chacha20-ietf-poly1305:probe@192.0.2.1:8388' ;;
            xray) link='vless://00000000-0000-4000-8000-000000000001@192.0.2.1:443?security=reality&flow=xtls-rprx-vision&sni=example.com&fp=chrome&pbk=AQIDBAUGBwgJCgsMDQ4PEBESExQVFhcYGRobHB0eHyA&sid=12' ;;
            *) die "set MIFI_ENGINE to ss or xray" ;;
        esac
    fi
    case "${MIFI_MODEL:-}" in
        t9|t10|a10|tmohs1|linkzone2|turbo2|'') ;;
        *) die "set MIFI_MODEL to t9, t10, a10, tmohs1, linkzone2 or turbo2" ;;
    esac
    case "${MIFI_LAN:-}" in *[!A-Za-z0-9_.-]*) die "invalid MIFI_LAN" ;; esac
    case "${MIFI_BOOT:-}" in manual|sysv|'') ;; *) die "invalid MIFI_BOOT" ;; esac
    # This only selects the transport. The target verifies the actual product.
    if { [ "${1:-}" = --keep ] && [ -x /data/qfort9/qfort9 ]; } ||
       cat /proc/device-tree/model /proc/cpuinfo /etc/model 2>/dev/null |
           tr '\000' '\n' | grep -qiE 'R717|RT410|MW43TM|TMOHS1|CT2MHS01|MDM9[0-9]{3}|Franklin (T9|A10|T10)|Alcatel LINKZONE 2'; then here=1; fi
    if [ -n "$here" ]; then
        [ "$(id -u)" = 0 ] || die "run locally as root"
        TMPDIR=/run
    else
        command -v ssh >/dev/null || die "ssh is missing on this computer"
    fi
    if [ "$action" = install ] && [ "$#" = 0 ] && { true </dev/tty; } 2>/dev/null; then
        echo "Paste a Shadowsocks or VLESS REALITY Vision link and press Enter."
        echo "To update and keep the server you already set, just press Enter."
        if tty_mode=$(stty -g </dev/tty 2>/dev/null); then
            trap 'stty "$tty_mode" </dev/tty' EXIT
            trap 'exit 1' HUP INT TERM
            stty -echo </dev/tty || die "cannot disable terminal echo"
        else
            tty_mode=''
            echo "Warning: input will be visible. Use --stdin to read from a private file."
        fi
        printf '> '
        IFS= read -r link </dev/tty || die "cannot read a link"
        if [ -n "$tty_mode" ]; then
            stty "$tty_mode" </dev/tty || die "cannot restore terminal"
            trap - EXIT HUP INT TERM
            echo
        fi
    fi

    umask 077
    tmp=$(mktemp -d "${TMPDIR:-/tmp}/qfort9.XXXXXX") || die "cannot create a temporary folder"
    trap 'rm -rf "${tmp:?}"' EXIT
    trap 'exit 1' HUP INT TERM

    mkdir "$tmp/qfort9" || die "cannot create staging folder"
    if [ -n "$link" ]; then
        printf '%s\n' "$link" | read_link >"$tmp/qfort9/server.new" || die "$(cat "$tmp/qfort9/server.new")"
    fi

    # Use the files next to this script if there are any, otherwise download them.
    src=$(dirname "$0")
    if [ "${1:-}" = --update ] || [ ! -f "$0" ] || [ ! -f "$src/qfort9/sslocal.gz" ]; then
        say "downloading"
        mkdir "$tmp/src"
        fetch SHA256SUMS >"$tmp/SHA256SUMS" || die "cannot download SHA256SUMS"
        fetch QforMiFi.tar.gz >"$tmp/src.tgz" || die "the download failed"
        verify || die "SHA256 verification failed, nothing installed"
        gzip -dc "$tmp/src.tgz" | tar -xf - -C "$tmp/src" || die "the download is damaged"
        rm -f "$tmp/src.tgz"
        src=$(echo "$tmp"/src/*)
        if [ "${1:-}" = --update ]; then
            sh "$src/install.sh" --local --keep || die "update failed"
            exit 0
        fi
    fi
    # For a new link only send the selected engine. On local updates avoid
    # copying the extracted archives a second time into the same RAM disk.
    ss='sslocal.gz LICENSE.shadowsocks-rust'
    xr='xray.gz LICENSE.Xray LICENSES.xray.gz'
    if [ -z "$link" ]; then engines="$ss $xr"
    elif grep -q "^METHOD='vless'$" "$tmp/qfort9/server.new"; then engines=$xr
    else engines=$ss; fi
    for f in qfort9 qformifi device.sh settings.conf proxy.txt direct.txt probe6.gz LICENSE.musl README.txt LICENSE.domain-list-community $engines; do
        case "$f" in
            *.gz)
                gzip -t "$src/qfort9/$f" || die "the files are damaged. Download them again."
                if [ -n "$here" ] && ln "$src/qfort9/$f" "$tmp/qfort9/$f" 2>/dev/null; then continue; fi ;;
        esac
        cp "$src/qfort9/$f" "$tmp/qfort9/" || die "cannot copy $f"
    done

    cp "$src/install.sh" "$tmp/qfort9/update.sh" || die "missing installer"
    printf '%s\n' "${MIFI_MODEL:-}" "${MIFI_LAN:-}" "${MIFI_BOOT:-}" "$action" >"$tmp/qfort9/request" || die "cannot prepare request"
    setup >"$tmp/setup" || die "cannot prepare setup"

    if [ -n "$here" ]; then
        sh "$tmp/setup"
    else
        say "connecting to the hotspot at $host. Enter its SSH password if asked."
        # Old SSH servers need the two older algorithms. "setup" goes last, so it is
        # missing if the connection breaks.
        COPYFILE_DISABLE=1 tar -cf - -C "$tmp" qfort9 setup |
            ssh -o HostKeyAlgorithms=+ssh-rsa -o KexAlgorithms=+diffie-hellman-group14-sha1 "root@$host" "$unpack"
    fi || die "not finished, see above"
}

main "$@"
