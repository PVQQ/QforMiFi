#!/bin/sh
# QforMiFi installer for a computer on hotspot Wi-Fi or a local root shell.
# MIFI_MODEL, MIFI_HOST, MIFI_LAN and MIFI_BOOT are optional overrides.
# sh install.sh [--local] [--check | --keep | 'ss://...']

url=https://github.com/PVQQ/QforMiFi/releases/download/v1.1.1
case "${MIFI_MODEL:-}" in
    turbo2) gateway=hotspot.webui ;;
    a10) gateway=mobile.hotspot ;;
    *) gateway=192.168.0.1 ;;
esac
host=${MIFI_HOST:-${T9_HOST:-$gateway}}

say() { echo "QforMiFi: $*"; }
die() { say "ERROR: $*" >&2; exit 1; }

# Read an ss:// link on stdin. Print the four settings as lines for settings.conf.
read_link() {
    LC_ALL=C awk '
        function fail(why) { print why; bad = 1; exit 1 }
        function hex(c) { return index("0123456789abcdef", tolower(c)) - 1 }
        function percent(s,    out, i) {
            out = ""
            while ((i = index(s, "%")) > 0) {
                if (substr(s, i + 1, 2) !~ /^[0-9A-Fa-f][0-9A-Fa-f]$/) fail("the link is damaged")
                out = out substr(s, 1, i - 1) sprintf("%c", hex(substr(s, i + 1, 1)) * 16 + hex(substr(s, i + 2, 1)))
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
        NR == 1 {
            gsub(/[ \t\r]/, "")
            if (substr($0, 1, 5) != "ss://") fail("the link must start with ss://")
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
            print "SERVER=\047" server "\047"
            print "PORT=\047" port + 0 "\047"
            print "METHOD=\047" method "\047"
            print "PASSWORD=\047" password "\047"
        }
        END { if (!NR) { print "no link"; exit 1 } exit bad }'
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
if [ ! -d "$base" ]; then
    free_kb=$(df -k /data | awk 'END {if (NF >= 4) print $(NF-2)}')
    case "$free_kb" in
        ''|*[!0-9]*) reject "Cannot check /data capacity." ;;
        *) [ "$free_kb" -ge 5120 ] || reject "Need 5 MiB free in /data on first install." ;;
    esac
fi
gzip -t sslocal.gz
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
if [ "$action" = check ] && [ ! -s $base/settings.conf ]; then
    printf "%s\n" "SERVER='192.0.2.1'" "PASSWORD='probe'" >>server.new
elif [ ! -s $base/settings.conf ] && ! grep -q '^SERVER=' server.new; then
    echo "The first install needs your ss:// link."
    exit 1
fi
if [ -f server.new ]; then
    awk '{ key = $0; sub(/=.*/, "", key) }
         NR == FNR { new[key] = $0; next }
         key in new { if (!done[key]++) print new[key]; next }
         { print }
         END { for (key in new) if (!done[key]) print new[key] }' server.new settings.conf >settings.new
    mv settings.new settings.conf
    rm server.new
fi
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


# Copy the files in this folder to /data. It has no room for two copies of
# sslocal.gz. The running proxy uses a copy in memory.
put() {
    mkdir -p $base
    for f in *; do
        [ -f "$f" ] || continue
        if cmp -s "$f" "$base/$f"; then continue; fi
        if [ "$f" = sslocal.gz ]; then rm -f $base/$f; fi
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
    for f in model boot device.sh qformifi probe6.gz LICENSE.musl; do
        [ -e "$old/base/$f" ] || rm -f "$base/$f"
    done
    cd "$old"/base && put || bad=1
    # "check" unpacks the previous sslocal, also if the proxy never stopped.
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
    [ "$#" -le 1 ] || die "usage: sh install.sh [--local] [--check | --keep | ss://...]"
    link=${1:-}
    case "$link" in
        --update) url=https://github.com/PVQQ/QforMiFi/releases/latest/download; link=''; here=1 ;;
        --keep) link='' ;;
        --check) link=''; action=check ;;
        -*) die "unknown option" ;;
    esac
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
    if [ "$#" = 0 ] && { true </dev/tty; } 2>/dev/null; then
        echo "Paste your Shadowsocks link (ss://...) and press Enter."
        echo "To update and keep the server you already set, just press Enter."
        printf '> '
        read -r link </dev/tty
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
    for file in sslocal.gz probe6.gz; do
        gzip -t "$src/qfort9/$file" || die "the files are damaged. Download them again."
    done
    for f in qfort9 qformifi device.sh settings.conf proxy.txt direct.txt sslocal.gz probe6.gz LICENSE.musl README.txt LICENSE.domain-list-community LICENSE.shadowsocks-rust; do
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
