#!/bin/sh
# QforMiFi installer for a computer on hotspot Wi-Fi or a local root shell.
# MIFI_MODEL, MIFI_HOST, MIFI_LAN and MIFI_BOOT are optional overrides.
# sh install.sh [--local] [--check] [--stdin | 'ss://...' | 'vless://...']
# sh install.sh [--local] --wizard

url=https://github.com/PVQQ/QforMiFi/releases/download/v1.5.0
case "${MIFI_MODEL:-}" in
    turbo2) gateway=hotspot.webui ;;
    a10) gateway=mobile.hotspot ;;
    *) gateway=192.168.0.1 ;;
esac
host=${MIFI_HOST:-$gateway}

say() { echo "QforMiFi: $*"; }
die() { say "ERROR: $*" >&2; exit 1; }

# The setup script reports two distinct states that need operator attention.
# Preserve both through local installs, SSH and the nested --update installer.
install_error() {
    case "$1" in 3|8) exit "$1" ;; *) die "$2" ;; esac
}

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
    # Retry only certificate failures. Truncate any partial first response.
    if command -v curl >/dev/null; then
        curl -q -fsSL --proto-redir '=https' "$url/$1" >"$2" && return 0
        case $? in
            60|77)
                update_roots >"$tmp/update-ca.pem" || return 1
                curl -q -fsSL --proto-redir '=https' --cacert "$tmp/update-ca.pem" "$url/$1" >"$2" && return 0 ;;
        esac
    elif command -v wget >/dev/null; then
        fetch_rc=0
        wget -qO- "$url/$1" >"$2" || fetch_rc=$?
        [ "$fetch_rc" != 0 ] || return 0
        if [ "$fetch_rc" = 5 ] && wget --help 2>&1 | grep -q -e '--ca-certificate'; then
            update_roots >"$tmp/update-ca.pem" || return 1
            wget --ca-certificate="$tmp/update-ca.pem" -qO- "$url/$1" >"$2" && return 0
        fi
    else
        echo 'No curl or wget. Use the verified offline archive. / 缺少下载工具，请用已校验的离线包。' >&2
        return 1
    fi
    echo 'Download failed. Check network, clock and CA certificates. / 下载失败，请检查网络、时间和 CA 证书。' >&2
    return 1
}

# Read only the entry for the archive. Do not let a manifest choose local paths.
verify() {
    expected=$(awk -v file="${archive:-QforMiFi.tar.gz}" '$2 == file && NF == 2 {print $1}'  "$tmp/SHA256SUMS")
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
base=/data/qformifi init=/etc/init.d/qformifi pid=/run/qformifi/main.pid
cd "$(dirname "$0")/qformifi"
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
mkdir /run/qformifi.install 2>/dev/null || reject "Another installer is active. If it was interrupted, reboot and retry."
trap 'rmdir /run/qformifi.install' EXIT
trap 'exit 1' HUP INT TERM
if [ -d /run/qformifi/snapshot.lock ] && [ "${MIFI_SNAPSHOT:-}" != yes ]; then exit 4; fi
configure_device
if [ "$action" = check ]; then
    resource_report
    echo 'QforMiFi: rough guide only, current RAM /data /run in MiB: SS 24/5/16, Xray 48/7/26.'
fi
# Prepare and check everything before touching /data.
gzip -t probe6.gz
gzip -t mifiweb.gz
if [ -s $base/settings.conf ]; then cp $base/settings.conf settings.conf; fi
for f in direct.txt proxy.txt gfw.db; do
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
if uses_xray settings.conf; then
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

if ! MIFI_BASE=$PWD MIFI_EXPECT_LAN=$lan sh ./qformifi probe >$log 2>&1; then cat $log; exit 1; fi
if [ "$action" = check ]; then echo "QforMiFi: preflight passed ($engine)"; exit 0; fi

# Keep a copy of the current version and its state.
if [ -d $base ]; then
    mkdir "$old"
    cp -R $base "$old"/base
    if [ -f $init ]; then cp -p $init "$old"/init; fi
elif [ -e "$init" ]; then
    reject "An old startup entry exists without its installation. Check $init first."
fi
main=$(cat $pid 2>/dev/null) || :
running=$($base/qformifi status 2>/dev/null | grep '^service: *running') || :


# The running proxy uses a copy in memory. Free the space for its replacement
# only after a complete backup exists, also when restoring a failed update.
put() {
    mkdir -p $base || return 1
    for f in sslocal.gz xray.gz; do
        if [ -f "$f" ] && ! cmp -s "$f" "$base/$f"; then rm -f "$base/$f" || return 1; fi
    done
    for f in *; do
        [ -f "$f" ] || continue
        if cmp -s "$f" "$base/$f"; then continue; fi
        pending=$(mktemp "$base/.stage.XXXXXX") || return 1
        cp "$f" "$pending" || return 1
        if [ "$f" = qformifi ]; then chmod 755 "$pending" || return 1; fi
        sync && mv "$pending" "$base/$f" || return 1
        pending=''
    done
    chmod 755 $base/qformifi || return 1
}

# Go back to the version, the service and the start at boot from before.
put_back() {
    bad=''
    # A proxy that was just started needs a moment to write its number.
    sleep 2
    if [ "$(cat $pid 2>/dev/null)" != "$main" ]; then $base/qformifi stop || bad=1; fi
    for f in *; do
        [ ! -f "$f" ] || [ -e "$old/base/$f" ] || rm -f "$base/$f" || bad=1
    done
    # An older updater cannot clean up a client it has never shipped.
    for client in sslocal xray; do
        if [ ! -f "$old/base/$client.gz" ] && [ -f "$client.gz" ]; then
            rm -f "/run/qformifi/$client" "/run/qformifi/$client.sum" "/run/qformifi/$client.new" || bad=1
        fi
    done
    cd "$old"/base && put || bad=1
    # "check" unpacks the previous engine, also if the proxy never stopped.
    if [ -n "$running" ]; then $base/qformifi check && $base/qformifi start || bad=1; fi
    if [ -f "$old"/init ]; then
        cp -p "$old"/init $init && update-rc.d qformifi defaults >/dev/null || bad=1
    elif [ -f $init ]; then
        rm -f $init || bad=1
        update-rc.d qformifi remove >/dev/null 2>&1 || bad=1
    fi
    [ -z "$bad" ] || return 1
    echo "The previous version is back."
}

finish() {
    result=$?
    set +e
    trap - EXIT
    # A second Ctrl-C must not stop this. The proxy needs TERM later, so do not ignore it.
    trap '' HUP INT
    trap : TERM PIPE
    case "$result" in 0|3) ;; *) result=1 ;; esac
    if [ -n "${pending:-}" ]; then rm -f "$pending" || result=8; pending=''; fi
    cat $log
    # 3 means that it works, but could not be set to start at boot.
    if [ $result != 0 ] && [ $result != 3 ]; then
        if [ -d "$old" ]; then
            (echo "This did not work. Putting the previous version back.")
            put_back </dev/null >$log 2>&1 || result=8
            cat $log
        elif [ -d "$base" ]; then
            # Fresh install. No previous files or startup entry existed.
            if [ -x "$base/qformifi" ]; then
                sleep 2
                "$base/qformifi" uninstall </dev/null >$log 2>&1 || result=8
            fi
            for f in *; do [ ! -f "$f" ] || rm -f "$base/$f" || result=8; done
            rmdir "$base" 2>/dev/null || result=8
        fi
    fi
    if [ -n "${pending:-}" ]; then rm -f "$pending" || result=8; fi
    rmdir /run/qformifi.install
    if [ "$result" = 8 ]; then
        echo "QforMiFi: ERROR: recovery incomplete. Inspect the hotspot before rebooting." >&2
        if [ -d "$old" ]; then echo "Private backup in $old (RAM only)." >&2; fi
    fi
    exit $result
}

# The messages go to a file until the end, so a lost connection cannot stop this.
echo "Starting the proxy. This takes about 20 seconds."
trap finish EXIT
for f in $unused; do rm -f "$base/$f"; done
put 2>$log
if [ "${MIFI_SNAPSHOT:-}" = yes ]; then
    # Snapshot restore commits lists and the node library before restarting.
    "$base/qformifi" check </dev/null >>$log 2>&1
    exit 0
fi
install_rc=0
$base/qformifi install </dev/null >>$log 2>&1 || install_rc=$?
# A boot registration warning still committed the new Web service.
case "$install_rc" in 0|3) ;; *) exit "$install_rc" ;; esac
# Show first sign-in instructions on the authenticated terminal.
# Management is optional: a firmware limitation must not break working traffic.
if ! "$base/qformifi" web activate; then
    echo "Web unavailable. Check LAN, ports and space. Run $base/qformifi web reset."
fi
exit "$install_rc"
EOF
}

# Unpacks the package on the hotspot and runs the setup. Keep it short: old SSH
# servers refuse commands over 1024 bytes.
unpack='umask 077; new=$(mktemp -d /run/qformifi.XXXXXX) || exit 1
if tar -xf - -C "$new"; then sh "$new/setup"; result=$?; else result=1; fi
if [ "$result" = 8 ] && [ -d "$new/old" ]; then
    rm -rf "$new/qformifi" "$new/setup" "$new/log"
else rm -rf "$new"; fi
exit "$result"'

# A panel session provides its own OpenSSH control socket. Do not silently
# authenticate a second time if that session has closed.
ssh_hotspot() {
    if [ -n "${MIFI_SSH_SOCKET:-}" ]; then
        ssh -S "$MIFI_SSH_SOCKET" -T -o ControlMaster=no -o BatchMode=yes -o ProxyCommand=false \
            -o ClearAllForwardings=yes "root@$host" "$@"
    else
        ssh -o HostKeyAlgorithms=+ssh-rsa -o KexAlgorithms=+diffie-hellman-group14-sha1 "root@$host" "$@"
    fi
}

# Always read interactive answers from a terminal, even when the installer
# itself came in on stdin. Leave normal terminal editing and echo enabled.
cleanup_install() {
    result=$?
    if [ "$result" = 8 ] && [ -d "$tmp/old" ]; then
        rm -rf "${tmp:?}/qformifi" "$tmp/setup" "$tmp/log" "$tmp/src" "$tmp/SHA256SUMS"
    else
        rm -rf "${tmp:?}"
    fi
}

prompt_link() {
    printf '> '
    IFS= read -r link </dev/tty || die "cannot read a link"
}

stage_link() {
    if [ -n "$link" ] && ! printf '%s\n' "$link" | read_link >"$tmp/qformifi/server.new"; then
        # A partial write can contain credentials. Only show a parser message.
        why=$(sed -n '1{ /=/!p; }' "$tmp/qformifi/server.new")
        die "${why:-cannot prepare node settings}"
    fi
}

wizard_text() {
    if [ "$lang" = zh ]; then printf '%s\n' "$2"; else printf '%s\n' "$1"; fi
}

wizard_ask() {
    wizard_text "$1" "$2"
    printf '> '
    IFS= read -r answer </dev/tty || die "No input. / 未收到输入。"
}

wizard_begin() {
    { true </dev/tty; } 2>/dev/null || die "--wizard needs a terminal. / 向导需要交互终端。"
    case "${MIFI_LANG:-}" in
        en|zh) lang=$MIFI_LANG ;;
        '') case "${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}" in zh*|ZH*) lang=zh ;; *) lang=en ;; esac ;;
        *) die "MIFI_LANG must be en or zh. / 请选择 en 或 zh。" ;;
    esac
    printf 'QforMiFi · 1 English / 2 中文 [%s]\n> ' "$lang"
    IFS= read -r answer </dev/tty || die "No input. / 未收到输入。"
    case "$answer" in 1|en) lang=en ;; 2|zh) lang=zh ;; '') ;; *) die "Choose 1 or 2. / 请选择 1 或 2。" ;; esac
    if [ -z "$here" ] && [ -z "${MIFI_HOST:-}" ]; then
        wizard_text "Join the main Wi-Fi. For A10 try mobile.hotspot, for Turbo 2 try hotspot.webui." \
                    "请连接主 Wi-Fi。A10 可试用 mobile.hotspot，Turbo 2 可试用 hotspot.webui。"
        wizard_ask "Hotspot SSH address [$host]" "热点 SSH 地址 [$host]"
        host=${answer:-$host}
    fi
}

wizard_device() {
    # Use the same model checks here and again on target during setup.
    # shellcheck disable=SC1090,SC1091
    . "$src/qformifi/device.sh" || die "missing device.sh"
    if [ -n "$here" ]; then
        target=local
        wizard_inventory >"$tmp/inventory" || die "device check failed"
    else
        target=$host
        wizard_text "Reading $host over SSH. Enter its root SSH password if prompted." \
                    "通过 SSH 检查 $host。如有提示，请输入热点的 root SSH 密码。"
        { cat "$src/qformifi/device.sh" && printf '\nwizard_inventory\n'; } |
            ssh_hotspot 'sh -s' >"$tmp/inventory" || die "SSH check failed. / SSH 检查失败。"
    fi

    # Treat SSH output as data. Never source or evaluate remote text.
    seen='' saved='' model='' boot='' sysv='' profile='' ram='' source='' data='' run='' hint=''
    while IFS='=' read -r key val; do
        case "$key" in
            detected) seen=$val ;;
            saved) saved=$val ;;
            boot) boot=$val ;;
            sysv) sysv=$val ;;
            profile) profile=$val ;;
            ram_available_kib) ram=$val ;;
            ram_source) source=$val ;;
            data_free_kib) data=$val ;;
            run_free_kib) run=$val ;;
            engine_hint) hint=$val ;;
        esac
    done <"$tmp/inventory"
    case "$seen" in t9|t10|a10|linkzone2|tmohs1|turbo2|rt410|conflict|'') ;; *) die "invalid device report" ;; esac
    case "$profile" in ss|xray|none) ;; *) die "invalid profile report" ;; esac
    case "$sysv" in yes|no) ;; *) die "invalid startup report" ;; esac
    case "$ram$source$data$run" in *[!a-zA-Z0-9]*) die "invalid resource report" ;; esac
    wizard_text "Detected model: ${seen:-unknown}" "自动识别机型：${seen:-未知}"
    if [ -z "${MIFI_MODEL:-}$saved" ]; then
        case "$seen" in
            rt410)
                wizard_ask "RT410: check the original carrier. 1 T-Mobile T10 / 2 AT&T A10" \
                           "RT410 请核对原运营商。1 T-Mobile T10 / 2 AT&T A10"
                case "$answer" in 1|t10) MIFI_MODEL=t10 ;; 2|a10) MIFI_MODEL=a10 ;; *) die "Choose T10 or A10. / 请选择 T10 或 A10。" ;; esac ;;
            '')
                wizard_ask "Check the label. Enter t9, t10, a10, linkzone2, tmohs1 or turbo2." \
                           "请核对标签，输入 t9、t10、a10、linkzone2、tmohs1 或 turbo2。"
                MIFI_MODEL=$answer ;;
        esac
    fi
    select_model "$seen" "${MIFI_MODEL:-}" "$saved"
    MIFI_MODEL=$model
    if [ "$sysv" = no ]; then
        [ "${MIFI_BOOT:-}" != sysv ] || die "SysV unavailable. / 不支持 SysV 自启。"
        wizard_text "No writable SysV startup. Start manually after each reboot." \
                    "无法设置 SysV 自启，重启后请手动启动。"
        MIFI_BOOT=manual
    elif [ -z "${MIFI_BOOT:-}" ]; then
        case "$boot" in manual) ;; *) boot=sysv ;; esac
        wizard_ask "Startup: 1 automatic (sysv) / 2 manual [$boot]" "启动方式：1 开机自启 (sysv) / 2 手动 [$boot]"
        case "${answer:-$boot}" in 1|sysv) MIFI_BOOT=sysv ;; 2|manual) MIFI_BOOT=manual ;; *) die "Choose 1 or 2. / 请选择 1 或 2。" ;; esac
    fi

    wizard_text "Available (KiB): RAM $ram ($source), /data $data, /run $run" \
                "当前可用 (KiB)：内存 $ram ($source)，/data $data，/run $run"
    wizard_text "Rough guide for RAM /data /run (MiB): Shadowsocks 24/5/16, Xray 48/7/26. No hardware guarantee." \
                "内存、/data、/run 参考值 (MiB)：Shadowsocks 24/5/16，Xray 48/7/26。估算不代表真机保证。"
    case "$hint" in
        xray) wizard_text "Both fit the estimate. Use Xray for VLESS + REALITY + Vision." \
                          "两者都符合估算值。VLESS + REALITY + Vision 请用 Xray。" ;;
        ss) wizard_text "Shadowsocks is recommended for the available resources." "按当前可用资源，建议使用 Shadowsocks。" ;;
        low) wizard_text "Low resources. Free space or RAM before installing." "可用资源不足，建议先释放空间或内存。" ;;
        unknown) wizard_text "Insufficient data for a recommendation." "数据不足，无法推荐。" ;;
        *) die "invalid resource report" ;;
    esac
    if [ "$profile" != none ]; then
        wizard_text "Press Enter to keep your current $profile server." "直接回车保留当前 $profile 节点。"
    fi
    wizard_text "Paste one ss:// or vless:// link. Visible on screen. Keep it private." "请粘贴一条 ss:// 或 vless:// 链接。输入可见，请勿录屏或分享。"
    prompt_link
    [ -n "$link" ] || [ "$profile" != none ] || die "A link is required. / 首次安装需要节点链接。"
}

wizard_confirm() {
    if [ -z "$link" ]; then selected=$profile
    elif [ "$engines" = "$xr" ]; then selected=xray
    else selected=ss; fi
    if [ "$selected" = ss ]; then selected=Shadowsocks; else selected='Xray (VLESS + REALITY + Vision)'; fi
    printf '%s · %s · %s · LAN=%s · %s\n' "$target" "$MIFI_MODEL" "$selected" "${MIFI_LAN:-auto}" "$MIFI_BOOT"
    wizard_ask "Run preflight, then install and start the proxy? [y/N]" "预检通过后安装并启动代理？[y/N]"
    case "$answer" in y|Y|yes|YES|是) ;; *) wizard_text "Cancelled." "已取消。"; exit 0 ;; esac
}

main() {
    here='' action=install wizard='' node='' archive=QforMiFi.tar.gz
    if [ "${1:-}" = --gfw-roots ]; then update_roots; return; fi
    if [ "${1:-}" = --parse ]; then read_link; return; fi
    if [ "${1:-}" = --node ]; then
        IFS= read -r link || die "missing node"
        case "$link" in
            ss://*) selected=ss; engine=sslocal ;;
            vless://*) selected=xray; engine=xray ;;
            *) exit 2 ;;
        esac
        target=${MIFI_BASE:-/data/qformifi}
        if [ -s "$target/$engine.gz" ]; then
            printf '%s\n' "$link" | "$target/qformifi" panel link
            exit $?
        fi
        # The background failover policy never downloads or changes engines.
        [ -z "${MIFI_REQUIRE_PID:-}" ] || exit 5
        node=$link
        here=1
        shift
    fi
    if [ "${1:-}" = --local ]; then here=1; shift; fi
    if [ "${1:-}" = --wizard ]; then
        [ "$#" = 1 ] || die "--wizard only combines with --local. / 向导只能与 --local 合用。"
        [ -z "${MIFI_ENGINE:-}" ] || die "Unset MIFI_ENGINE for --wizard. / 使用向导前请取消 MIFI_ENGINE。"
        wizard=1
        shift
    fi
    if [ "${1:-}" = --check ]; then action=check; shift; fi
    [ "$#" -le 1 ] || die "usage: sh install.sh [--local] --wizard or sh install.sh [--local] [--check] [--stdin | LINK]"
    link=${node:-${1:-}}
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
    if [ -n "${MIFI_SSH_SOCKET:-}" ]; then
        [ -z "$here" ] || die "MIFI_SSH_SOCKET requires remote installation"
        [ -n "${MIFI_HOST:-}" ] || die "MIFI_SSH_SOCKET requires MIFI_HOST"
        case "$MIFI_SSH_SOCKET" in /*) ;; *) die "MIFI_SSH_SOCKET must be an absolute path" ;; esac
    elif { [ "${1:-}" = --keep ] && [ -x /data/qformifi/qformifi ]; } ||
       cat /proc/device-tree/model /proc/cpuinfo /etc/model 2>/dev/null |
           tr '\000' '\n' | grep -qiE 'R717|RT410|MW43TM|TMOHS1|CT2MHS01|MDM9[0-9]{3}|Franklin (T9|A10|T10)|Alcatel LINKZONE 2'; then here=1; fi
    if [ -n "$here" ]; then
        [ "$(id -u)" = 0 ] || die "run locally as root"
        TMPDIR=/run
    else
        command -v ssh >/dev/null || die "ssh is missing on this computer"
    fi
    if [ -n "$wizard" ]; then wizard_begin; fi
    if [ -z "$here" ] && [ -n "$wizard${MIFI_SSH_SOCKET:-}" ]; then
        case "$host" in ''|-*|*[!a-zA-Z0-9_.:-]*) die "invalid SSH address" ;; esac
    fi

    umask 077
    tmp=$(mktemp -d "${TMPDIR:-/tmp}/qformifi.XXXXXX") || die "cannot create a temporary folder"
    trap cleanup_install EXIT
    trap 'exit 1' HUP INT TERM

    mkdir "$tmp/qformifi" || die "cannot create staging folder"
    if [ -z "$wizard$node" ] && [ "$action" = install ] && [ "$#" = 0 ] && { true </dev/tty; } 2>/dev/null; then
        echo "Paste a Shadowsocks or VLESS REALITY Vision link and press Enter. Input is visible. Keep it private."
        echo "To update and keep the server you already set, just press Enter."
        prompt_link
    fi
    stage_link

    # Use the files next to this script if there are any, otherwise download them.
    src=$(dirname "$0")
    if [ -n "$node" ] || [ "${1:-}" = --update ] || [ ! -f "$0" ] ||
       { [ ! -f "$src/qformifi/sslocal.gz" ] && [ ! -f "$src/qformifi/xray.gz" ]; }; then
        say "downloading"
        mkdir "$tmp/src"
        fetch SHA256SUMS "$tmp/SHA256SUMS" || die "cannot download SHA256SUMS"
        if [ "${1:-}" = --update ] && [ -s /data/qformifi/settings.conf ]; then
            if [ -s /data/qformifi/xray.gz ]; then selected=xray; else selected=ss; fi
        elif [ -n "$link" ]; then
            if grep -q "^METHOD='vless'$" "$tmp/qformifi/server.new"; then selected=xray; else selected=ss; fi
        else selected=''; fi
        if [ -n "$selected" ] && awk -v f="QforMiFi-$selected.tar.gz" '$2==f {found=1} END {exit !found}' "$tmp/SHA256SUMS"; then
            archive=QforMiFi-$selected.tar.gz
        fi
        if [ -n "$here" ]; then
            # Reserve staging + extracted files before a mobile update.
            case "$archive" in *-ss.tar.gz) budget=11000 ;; *-xray.tar.gz) budget=15000 ;; *) budget=24000 ;; esac
            remaining=$(df -k "$tmp" | awk 'END {print $(NF-2)}')
            [ "$remaining" -ge "$budget" ] || die "insufficient /run space for download"
        fi
        fetch "$archive" "$tmp/src.tgz" || die "the download failed"
        verify || die "SHA256 verification failed, nothing installed"
        gzip -dc "$tmp/src.tgz" | tar -xf - -C "$tmp/src" || die "the download is damaged"
        rm -f "$tmp/src.tgz"
        src=$(echo "$tmp"/src/*)
        if [ "${1:-}" = --update ]; then
            sh "$src/install.sh" --local --keep || install_error "$?" "update failed"
            exit 0
        fi
    fi
    if [ -n "$wizard" ]; then
        wizard_device
        stage_link
    fi
    # For a new link only send the selected engine. On local updates avoid
    # copying the extracted archives a second time into the same RAM disk.
    ss='sslocal.gz LICENSE.shadowsocks-rust'
    xr='xray.gz LICENSE.Xray LICENSES.xray.gz'
    if [ -z "$link" ]; then
        engines=''
        if [ -f "$src/qformifi/sslocal.gz" ]; then engines=$ss; fi
        if [ -f "$src/qformifi/xray.gz" ]; then engines="$engines $xr"; fi
        [ -n "$engines" ] || die "client missing"
    elif grep -q "^METHOD='vless'$" "$tmp/qformifi/server.new"; then engines=$xr
    else engines=$ss; fi
    if [ -n "$wizard" ]; then wizard_confirm; fi
    for f in qformifi device.sh panel.sh web.sh web-api.sh insights.sh nodes.sh snapshot.sh gfw.sh mifiweb.gz LICENSE.mbedtls settings.conf proxy.txt direct.txt probe6.gz LICENSE.musl README.txt LICENSE.domain-list-community $engines; do
        case "$f" in
            *.gz)
                gzip -t "$src/qformifi/$f" || die "the files are damaged. Download them again."
                if [ -n "$here" ] && ln "$src/qformifi/$f" "$tmp/qformifi/$f" 2>/dev/null; then continue; fi ;;
        esac
        cp "$src/qformifi/$f" "$tmp/qformifi/" || die "cannot copy $f"
    done

    cp "$src/install.sh" "$tmp/qformifi/update.sh" || die "missing installer"
    printf '%s\n' "${MIFI_MODEL:-}" "${MIFI_LAN:-}" "${MIFI_BOOT:-}" "$action" >"$tmp/qformifi/request" || die "cannot prepare request"
    setup >"$tmp/setup" || die "cannot prepare setup"

    if [ -n "$here" ]; then
        sh "$tmp/setup"
    else
        if [ -n "$wizard" ]; then
            wizard_text "Connecting to $host. Enter the root SSH password again if prompted." \
                        "正在连接 $host。如有提示，请再次输入 root SSH 密码。"
        else
            say "connecting to the hotspot at $host. Enter its SSH password if asked."
        fi
        # Old SSH servers need the two older algorithms. "setup" goes last, so it is
        # missing if the connection breaks.
        COPYFILE_DISABLE=1 tar -cf - -C "$tmp" qformifi setup |
            ssh_hotspot "$unpack"
    fi || install_error "$?" "not finished, see above"
}

# Public roots for GitHub release downloads on firmware with an old trust store.
# Subset of Mozilla certdata via https://github.com/certifi/python-certifi/tree/bf6a4859116b0cba96673893e394298bbe529b1f
# This Source Code Form is subject to the terms of the Mozilla Public License,
# v. 2.0. If a copy of the MPL was not distributed with this file, You can obtain
# one at https://mozilla.org/MPL/2.0/.
update_roots() {
    cat <<'QFM_ROOTS'
-----BEGIN CERTIFICATE-----
MIIDXzCCAkegAwIBAgILBAAAAAABIVhTCKIwDQYJKoZIhvcNAQELBQAwTDEgMB4G
A1UECxMXR2xvYmFsU2lnbiBSb290IENBIC0gUjMxEzARBgNVBAoTCkdsb2JhbFNp
Z24xEzARBgNVBAMTCkdsb2JhbFNpZ24wHhcNMDkwMzE4MTAwMDAwWhcNMjkwMzE4
MTAwMDAwWjBMMSAwHgYDVQQLExdHbG9iYWxTaWduIFJvb3QgQ0EgLSBSMzETMBEG
A1UEChMKR2xvYmFsU2lnbjETMBEGA1UEAxMKR2xvYmFsU2lnbjCCASIwDQYJKoZI
hvcNAQEBBQADggEPADCCAQoCggEBAMwldpB5BngiFvXAg7aEyiie/QV2EcWtiHL8
RgJDx7KKnQRfJMsuS+FggkbhUqsMgUdwbN1k0ev1LKMPgj0MK66X17YUhhB5uzsT
gHeMCOFJ0mpiLx9e+pZo34knlTifBtc+ycsmWQ1z3rDI6SYOgxXG71uL0gRgykmm
KPZpO/bLyCiR5Z2KYVc3rHQU3HTgOu5yLy6c+9C7v/U9AOEGM+iCK65TpjoWc4zd
QQ4gOsC0p6Hpsk+QLjJg6VfLuQSSaGjlOCZgdbKfd/+RFO+uIEn8rUAVSNECMWEZ
XriX7613t2Saer9fwRPvm2L7DWzgVGkWqQPabumDk3F2xmmFghcCAwEAAaNCMEAw
DgYDVR0PAQH/BAQDAgEGMA8GA1UdEwEB/wQFMAMBAf8wHQYDVR0OBBYEFI/wS3+o
LkUkrk1Q+mOai97i3Ru8MA0GCSqGSIb3DQEBCwUAA4IBAQBLQNvAUKr+yAzv95ZU
RUm7lgAJQayzE4aGKAczymvmdLm6AC2upArT9fHxD4q/c2dKg8dEe3jgr25sbwMp
jjM5RcOO5LlXbKr8EpbsU8Yt5CRsuZRj+9xTaGdWPoO4zzUhw8lo/s7awlOqzJCK
6fBdRoyV3XpYKBovHd7NADdBj+1EbddTKJd+82cEHhXXipa0095MJ6RMG3NzdvQX
mcIfeg7jLQitChws/zyrVQ4PkX4268NXSb7hLi18YIvDQVETI53O9zJrlAGomecs
Mx86OyXShkDOOyyGeMlhLxS67ttVb9+E7gUJTb0o2HLO02JQZR7rkpeDMdmztcpH
WD9f
-----END CERTIFICATE-----
-----BEGIN CERTIFICATE-----
MIIDjjCCAnagAwIBAgIQAzrx5qcRqaC7KGSxHQn65TANBgkqhkiG9w0BAQsFADBh
MQswCQYDVQQGEwJVUzEVMBMGA1UEChMMRGlnaUNlcnQgSW5jMRkwFwYDVQQLExB3
d3cuZGlnaWNlcnQuY29tMSAwHgYDVQQDExdEaWdpQ2VydCBHbG9iYWwgUm9vdCBH
MjAeFw0xMzA4MDExMjAwMDBaFw0zODAxMTUxMjAwMDBaMGExCzAJBgNVBAYTAlVT
MRUwEwYDVQQKEwxEaWdpQ2VydCBJbmMxGTAXBgNVBAsTEHd3dy5kaWdpY2VydC5j
b20xIDAeBgNVBAMTF0RpZ2lDZXJ0IEdsb2JhbCBSb290IEcyMIIBIjANBgkqhkiG
9w0BAQEFAAOCAQ8AMIIBCgKCAQEAuzfNNNx7a8myaJCtSnX/RrohCgiN9RlUyfuI
2/Ou8jqJkTx65qsGGmvPrC3oXgkkRLpimn7Wo6h+4FR1IAWsULecYxpsMNzaHxmx
1x7e/dfgy5SDN67sH0NO3Xss0r0upS/kqbitOtSZpLYl6ZtrAGCSYP9PIUkY92eQ
q2EGnI/yuum06ZIya7XzV+hdG82MHauVBJVJ8zUtluNJbd134/tJS7SsVQepj5Wz
tCO7TG1F8PapspUwtP1MVYwnSlcUfIKdzXOS0xZKBgyMUNGPHgm+F6HmIcr9g+UQ
vIOlCsRnKPZzFBQ9RnbDhxSJITRNrw9FDKZJobq7nMWxM4MphQIDAQABo0IwQDAP
BgNVHRMBAf8EBTADAQH/MA4GA1UdDwEB/wQEAwIBhjAdBgNVHQ4EFgQUTiJUIBiV
5uNu5g/6+rkS7QYXjzkwDQYJKoZIhvcNAQELBQADggEBAGBnKJRvDkhj6zHd6mcY
1Yl9PMWLSn/pvtsrF9+wX3N3KjITOYFnQoQj8kVnNeyIv/iPsGEMNKSuIEyExtv4
NeF22d+mQrvHRAiGfzZ0JFrabA0UWTW98kndth/Jsw1HKj2ZL7tcu7XUIOGZX1NG
Fdtom/DzMNU+MeKNhJ7jitralj41E6Vf8PlwUHBHQRFXGU7Aj64GxJUTFy8bJZ91
8rGOmaFvE7FBcf6IKshPECBV1/MUReXgRPTqh5Uykw7+U0b6LJ3/iyK5S9kJRaTe
pLiaWN0bfVKfjllDiIGknibVb63dDcY3fe0Dkhvld1927jyNxF1WW6LZZm6zNTfl
MrY=
-----END CERTIFICATE-----
-----BEGIN CERTIFICATE-----
MIICPzCCAcWgAwIBAgIQBVVWvPJepDU1w6QP1atFcjAKBggqhkjOPQQDAzBhMQsw
CQYDVQQGEwJVUzEVMBMGA1UEChMMRGlnaUNlcnQgSW5jMRkwFwYDVQQLExB3d3cu
ZGlnaWNlcnQuY29tMSAwHgYDVQQDExdEaWdpQ2VydCBHbG9iYWwgUm9vdCBHMzAe
Fw0xMzA4MDExMjAwMDBaFw0zODAxMTUxMjAwMDBaMGExCzAJBgNVBAYTAlVTMRUw
EwYDVQQKEwxEaWdpQ2VydCBJbmMxGTAXBgNVBAsTEHd3dy5kaWdpY2VydC5jb20x
IDAeBgNVBAMTF0RpZ2lDZXJ0IEdsb2JhbCBSb290IEczMHYwEAYHKoZIzj0CAQYF
K4EEACIDYgAE3afZu4q4C/sLfyHS8L6+c/MzXRq8NOrexpu80JX28MzQC7phW1FG
fp4tn+6OYwwX7Adw9c+ELkCDnOg/QW07rdOkFFk2eJ0DQ+4QE2xy3q6Ip6FrtUPO
Z9wj/wMco+I+o0IwQDAPBgNVHRMBAf8EBTADAQH/MA4GA1UdDwEB/wQEAwIBhjAd
BgNVHQ4EFgQUs9tIpPmhxdiuNkHMEWNpYim8S8YwCgYIKoZIzj0EAwMDaAAwZQIx
AK288mw/EkrRLTnDCgmXc/SINoyIJ7vmiI1Qhadj+Z4y3maTD/HMsQmP3Wyr+mt/
oAIwOWZbwmSNuJ5Q3KjVSaLtx9zRSX8XAbjIho9OjIgrqJqpisXRAL34VOKa5Vt8
sycX
-----END CERTIFICATE-----
-----BEGIN CERTIFICATE-----
MIIFkDCCA3igAwIBAgIQBZsbV56OITLiOQe9p3d1XDANBgkqhkiG9w0BAQwFADBi
MQswCQYDVQQGEwJVUzEVMBMGA1UEChMMRGlnaUNlcnQgSW5jMRkwFwYDVQQLExB3
d3cuZGlnaWNlcnQuY29tMSEwHwYDVQQDExhEaWdpQ2VydCBUcnVzdGVkIFJvb3Qg
RzQwHhcNMTMwODAxMTIwMDAwWhcNMzgwMTE1MTIwMDAwWjBiMQswCQYDVQQGEwJV
UzEVMBMGA1UEChMMRGlnaUNlcnQgSW5jMRkwFwYDVQQLExB3d3cuZGlnaWNlcnQu
Y29tMSEwHwYDVQQDExhEaWdpQ2VydCBUcnVzdGVkIFJvb3QgRzQwggIiMA0GCSqG
SIb3DQEBAQUAA4ICDwAwggIKAoICAQC/5pBzaN675F1KPDAiMGkz7MKnJS7JIT3y
ithZwuEppz1Yq3aaza57G4QNxDAf8xukOBbrVsaXbR2rsnnyyhHS5F/WBTxSD1If
xp4VpX6+n6lXFllVcq9ok3DCsrp1mWpzMpTREEQQLt+C8weE5nQ7bXHiLQwb7iDV
ySAdYyktzuxeTsiT+CFhmzTrBcZe7FsavOvJz82sNEBfsXpm7nfISKhmV1efVFiO
DCu3T6cw2Vbuyntd463JT17lNecxy9qTXtyOj4DatpGYQJB5w3jHtrHEtWoYOAMQ
jdjUN6QuBX2I9YI+EJFwq1WCQTLX2wRzKm6RAXwhTNS8rhsDdV14Ztk6MUSaM0C/
CNdaSaTC5qmgZ92kJ7yhTzm1EVgX9yRcRo9k98FpiHaYdj1ZXUJ2h4mXaXpI8OCi
EhtmmnTK3kse5w5jrubU75KSOp493ADkRSWJtppEGSt+wJS00mFt6zPZxd9LBADM
fRyVw4/3IbKyEbe7f/LVjHAsQWCqsWMYRJUadmJ+9oCw++hkpjPRiQfhvbfmQ6QY
uKZ3AeEPlAwhHbJUKSWJbOUOUlFHdL4mrLZBdd56rF+NP8m800ERElvlEFDrMcXK
chYiCd98THU/Y+whX8QgUWtvsauGi0/C1kVfnSD8oR7FwI+isX4KJpn15GkvmB0t
9dmpsh3lGwIDAQABo0IwQDAPBgNVHRMBAf8EBTADAQH/MA4GA1UdDwEB/wQEAwIB
hjAdBgNVHQ4EFgQU7NfjgtJxXWRM3y5nP+e6mK4cD08wDQYJKoZIhvcNAQEMBQAD
ggIBALth2X2pbL4XxJEbw6GiAI3jZGgPVs93rnD5/ZpKmbnJeFwMDF/k5hQpVgs2
SV1EY+CtnJYYZhsjDT156W1r1lT40jzBQ0CuHVD1UvyQO7uYmWlrx8GnqGikJ9yd
+SeuMIW59mdNOj6PWTkiU0TryF0Dyu1Qen1iIQqAyHNm0aAFYF/opbSnr6j3bTWc
fFqK1qI4mfN4i/RN0iAL3gTujJtHgXINwBQy7zBZLq7gcfJW5GqXb5JQbZaNaHqa
sjYUegbyJLkJEVDXCLG4iXqEI2FCKeWjzaIgQdfRnGTZ6iahixTXTBmyUEFxPT9N
cCOGDErcgdLMMpSEDQgJlxxPwO5rIHQw0uA5NBCFIRUBCOhVMt5xSdkoF1BN5r5N
0XWs0Mr7QbhDparTwwVETyw2m+L64kW4I1NsBm9nVX9GtUw/bihaeSbSpKhil9Ie
4u1Ki7wb/UdKDd9nZn6yW0HQO+T0O/QEY+nvwlQAUaCKKsnOeMzV6ocEGLPOr0mI
r/OSmbaz5mEP0oUA51Aa5BuVnRmhuZyxm7EAHu/QD09CbMkKvO5D+jpxpchNJqU1
/YldvIViHTLSoCtU7ZpXwdv6EM8Zt4tKG48BtieVU+i2iW1bvGjUI+iLUaJW+fCm
gKDWHrO8Dw9TdSmq6hN35N6MgSGtBxBHEa2HPQfRdbzP82Z+
-----END CERTIFICATE-----
-----BEGIN CERTIFICATE-----
MIIF3jCCA8agAwIBAgIQAf1tMPyjylGoG7xkDjUDLTANBgkqhkiG9w0BAQwFADCB
iDELMAkGA1UEBhMCVVMxEzARBgNVBAgTCk5ldyBKZXJzZXkxFDASBgNVBAcTC0pl
cnNleSBDaXR5MR4wHAYDVQQKExVUaGUgVVNFUlRSVVNUIE5ldHdvcmsxLjAsBgNV
BAMTJVVTRVJUcnVzdCBSU0EgQ2VydGlmaWNhdGlvbiBBdXRob3JpdHkwHhcNMTAw
MjAxMDAwMDAwWhcNMzgwMTE4MjM1OTU5WjCBiDELMAkGA1UEBhMCVVMxEzARBgNV
BAgTCk5ldyBKZXJzZXkxFDASBgNVBAcTC0plcnNleSBDaXR5MR4wHAYDVQQKExVU
aGUgVVNFUlRSVVNUIE5ldHdvcmsxLjAsBgNVBAMTJVVTRVJUcnVzdCBSU0EgQ2Vy
dGlmaWNhdGlvbiBBdXRob3JpdHkwggIiMA0GCSqGSIb3DQEBAQUAA4ICDwAwggIK
AoICAQCAEmUXNg7D2wiz0KxXDXbtzSfTTK1Qg2HiqiBNCS1kCdzOiZ/MPans9s/B
3PHTsdZ7NygRK0faOca8Ohm0X6a9fZ2jY0K2dvKpOyuR+OJv0OwWIJAJPuLodMkY
tJHUYmTbf6MG8YgYapAiPLz+E/CHFHv25B+O1ORRxhFnRghRy4YUVD+8M/5+bJz/
Fp0YvVGONaanZshyZ9shZrHUm3gDwFA66Mzw3LyeTP6vBZY1H1dat//O+T23LLb2
VN3I5xI6Ta5MirdcmrS3ID3KfyI0rn47aGYBROcBTkZTmzNg95S+UzeQc0PzMsNT
79uq/nROacdrjGCT3sTHDN/hMq7MkztReJVni+49Vv4M0GkPGw/zJSZrM233bkf6
c0Plfg6lZrEpfDKEY1WJxA3Bk1QwGROs0303p+tdOmw1XNtB1xLaqUkL39iAigmT
Yo61Zs8liM2EuLE/pDkP2QKe6xJMlXzzawWpXhaDzLhn4ugTncxbgtNMs+1b/97l
c6wjOy0AvzVVdAlJ2ElYGn+SNuZRkg7zJn0cTRe8yexDJtC/QV9AqURE9JnnV4ee
UB9XVKg+/XRjL7FQZQnmWEIuQxpMtPAlR1n6BB6T1CZGSlCBst6+eLf8ZxXhyVeE
Hg9j1uliutZfVS7qXMYoCAQlObgOK6nyTJccBz8NUvXt7y+CDwIDAQABo0IwQDAd
BgNVHQ4EFgQUU3m/WqorSs9UgOHYm8Cd8rIDZsswDgYDVR0PAQH/BAQDAgEGMA8G
A1UdEwEB/wQFMAMBAf8wDQYJKoZIhvcNAQEMBQADggIBAFzUfA3P9wF9QZllDHPF
Up/L+M+ZBn8b2kMVn54CVVeWFPFSPCeHlCjtHzoBN6J2/FNQwISbxmtOuowhT6KO
VWKR82kV2LyI48SqC/3vqOlLVSoGIG1VeCkZ7l8wXEskEVX/JJpuXior7gtNn3/3
ATiUFJVDBwn7YKnuHKsSjKCaXqeYalltiz8I+8jRRa8YFWSQEg9zKC7F4iRO/Fjs
8PRF/iKz6y+O0tlFYQXBl2+odnKPi4w2r78NBc5xjeambx9spnFixdjQg3IM8WcR
iQycE0xyNN+81XHfqnHd4blsjDwSXWXavVcStkNr/+XeTWYRUc+ZruwXtuhxkYze
Sf7dNXGiFSeUHM9h4ya7b6NnJSFd5t0dCy5oGzuCr+yDZ4XUmFF0sbmZgIn/f3gZ
XHlKYC6SQK5MNyosycdiyA5d9zZbyuAlJQG03RoHnHcAP9Dc1ew91Pq7P8yF1m9/
qS3fuQL39ZeatTXaw2ewh0qpKJ4jjv9cJ2vhsE/zB+4ALtRZh8tSQZXq9EfX7mRB
VXyNWQKV3WKdwrnuWih0hKWbt5DHDAff9Yk2dDLWKMGwsAvgnEzDHNb842m1R0aB
L6KCq9NjRHDEjf8tM7qtj3u1cIiuPhnPQCjY/MiQu12ZIvVS5ljFH4gxQ+6IHdfG
jjxDah2nGN59PRbxYvnKkKj9
-----END CERTIFICATE-----
-----BEGIN CERTIFICATE-----
MIICjzCCAhWgAwIBAgIQXIuZxVqUxdJxVt7NiYDMJjAKBggqhkjOPQQDAzCBiDEL
MAkGA1UEBhMCVVMxEzARBgNVBAgTCk5ldyBKZXJzZXkxFDASBgNVBAcTC0plcnNl
eSBDaXR5MR4wHAYDVQQKExVUaGUgVVNFUlRSVVNUIE5ldHdvcmsxLjAsBgNVBAMT
JVVTRVJUcnVzdCBFQ0MgQ2VydGlmaWNhdGlvbiBBdXRob3JpdHkwHhcNMTAwMjAx
MDAwMDAwWhcNMzgwMTE4MjM1OTU5WjCBiDELMAkGA1UEBhMCVVMxEzARBgNVBAgT
Ck5ldyBKZXJzZXkxFDASBgNVBAcTC0plcnNleSBDaXR5MR4wHAYDVQQKExVUaGUg
VVNFUlRSVVNUIE5ldHdvcmsxLjAsBgNVBAMTJVVTRVJUcnVzdCBFQ0MgQ2VydGlm
aWNhdGlvbiBBdXRob3JpdHkwdjAQBgcqhkjOPQIBBgUrgQQAIgNiAAQarFRaqflo
I+d61SRvU8Za2EurxtW20eZzca7dnNYMYf3boIkDuAUU7FfO7l0/4iGzzvfUinng
o4N+LZfQYcTxmdwlkWOrfzCjtHDix6EznPO/LlxTsV+zfTJ/ijTjeXmjQjBAMB0G
A1UdDgQWBBQ64QmG1M8ZwpZ2dEl23OA1xmNjmjAOBgNVHQ8BAf8EBAMCAQYwDwYD
VR0TAQH/BAUwAwEB/zAKBggqhkjOPQQDAwNoADBlAjA2Z6EWCNzklwBBHU6+4WMB
zzuqQhFkoJ2UOQIReVx7Hfpkue4WQrO/isIJxOzksU0CMQDpKmFHjFJKS04YcPbW
RNZu9YO6bVi9JNlWSOrvxKJGgYhqOkbRqZtNyWHa0V1Xahg=
-----END CERTIFICATE-----
-----BEGIN CERTIFICATE-----
MIIFazCCA1OgAwIBAgIRAIIQz7DSQONZRGPgu2OCiwAwDQYJKoZIhvcNAQELBQAw
TzELMAkGA1UEBhMCVVMxKTAnBgNVBAoTIEludGVybmV0IFNlY3VyaXR5IFJlc2Vh
cmNoIEdyb3VwMRUwEwYDVQQDEwxJU1JHIFJvb3QgWDEwHhcNMTUwNjA0MTEwNDM4
WhcNMzUwNjA0MTEwNDM4WjBPMQswCQYDVQQGEwJVUzEpMCcGA1UEChMgSW50ZXJu
ZXQgU2VjdXJpdHkgUmVzZWFyY2ggR3JvdXAxFTATBgNVBAMTDElTUkcgUm9vdCBY
MTCCAiIwDQYJKoZIhvcNAQEBBQADggIPADCCAgoCggIBAK3oJHP0FDfzm54rVygc
h77ct984kIxuPOZXoHj3dcKi/vVqbvYATyjb3miGbESTtrFj/RQSa78f0uoxmyF+
0TM8ukj13Xnfs7j/EvEhmkvBioZxaUpmZmyPfjxwv60pIgbz5MDmgK7iS4+3mX6U
A5/TR5d8mUgjU+g4rk8Kb4Mu0UlXjIB0ttov0DiNewNwIRt18jA8+o+u3dpjq+sW
T8KOEUt+zwvo/7V3LvSye0rgTBIlDHCNAymg4VMk7BPZ7hm/ELNKjD+Jo2FR3qyH
B5T0Y3HsLuJvW5iB4YlcNHlsdu87kGJ55tukmi8mxdAQ4Q7e2RCOFvu396j3x+UC
B5iPNgiV5+I3lg02dZ77DnKxHZu8A/lJBdiB3QW0KtZB6awBdpUKD9jf1b0SHzUv
KBds0pjBqAlkd25HN7rOrFleaJ1/ctaJxQZBKT5ZPt0m9STJEadao0xAH0ahmbWn
OlFuhjuefXKnEgV4We0+UXgVCwOPjdAvBbI+e0ocS3MFEvzG6uBQE3xDk3SzynTn
jh8BCNAw1FtxNrQHusEwMFxIt4I7mKZ9YIqioymCzLq9gwQbooMDQaHWBfEbwrbw
qHyGO0aoSCqI3Haadr8faqU9GY/rOPNk3sgrDQoo//fb4hVC1CLQJ13hef4Y53CI
rU7m2Ys6xt0nUW7/vGT1M0NPAgMBAAGjQjBAMA4GA1UdDwEB/wQEAwIBBjAPBgNV
HRMBAf8EBTADAQH/MB0GA1UdDgQWBBR5tFnme7bl5AFzgAiIyBpY9umbbjANBgkq
hkiG9w0BAQsFAAOCAgEAVR9YqbyyqFDQDLHYGmkgJykIrGF1XIpu+ILlaS/V9lZL
ubhzEFnTIZd+50xx+7LSYK05qAvqFyFWhfFQDlnrzuBZ6brJFe+GnY+EgPbk6ZGQ
3BebYhtF8GaV0nxvwuo77x/Py9auJ/GpsMiu/X1+mvoiBOv/2X/qkSsisRcOj/KK
NFtY2PwByVS5uCbMiogziUwthDyC3+6WVwW6LLv3xLfHTjuCvjHIInNzktHCgKQ5
ORAzI4JMPJ+GslWYHb4phowim57iaztXOoJwTdwJx4nLCgdNbOhdjsnvzqvHu7Ur
TkXWStAmzOVyyghqpZXjFaH3pO3JLF+l+/+sKAIuvtd7u+Nxe5AW0wdeRlN8NwdC
jNPElpzVmbUq4JUagEiuTDkHzsxHpFKVK7q4+63SM1N95R1NbdWhscdCb+ZAJzVc
oyi3B43njTOQ5yOf+1CceWxG1bQVs5ZufpsMljq4Ui0/1lvh+wjChP4kqKOJ2qxq
4RgqsahDYVvTH9w7jXbyLeiNdd8XM2w9U/t7y0Ff/9yi0GE44Za4rF2LN9d11TPA
mRGunUHBcnWEvgJBQl9nJEiU0Zsnvgc/ubhPgXRR4Xq37Z0j4r7g1SgEEzwxA57d
emyPxgcYxn/eR44/KJ4EBs+lVDR3veyJm+kXQ99b21/+jh5Xos1AnX5iItreGCc=
-----END CERTIFICATE-----
-----BEGIN CERTIFICATE-----
MIIFgzCCA2ugAwIBAgIORea7A4Mzw4VlSOb/RVEwDQYJKoZIhvcNAQEMBQAwTDEg
MB4GA1UECxMXR2xvYmFsU2lnbiBSb290IENBIC0gUjYxEzARBgNVBAoTCkdsb2Jh
bFNpZ24xEzARBgNVBAMTCkdsb2JhbFNpZ24wHhcNMTQxMjEwMDAwMDAwWhcNMzQx
MjEwMDAwMDAwWjBMMSAwHgYDVQQLExdHbG9iYWxTaWduIFJvb3QgQ0EgLSBSNjET
MBEGA1UEChMKR2xvYmFsU2lnbjETMBEGA1UEAxMKR2xvYmFsU2lnbjCCAiIwDQYJ
KoZIhvcNAQEBBQADggIPADCCAgoCggIBAJUH6HPKZvnsFMp7PPcNCPG0RQssgrRI
xutbPK6DuEGSMxSkb3/pKszGsIhrxbaJ0cay/xTOURQh7ErdG1rG1ofuTToVBu1k
ZguSgMpE3nOUTvOniX9PeGMIyBJQbUJmL025eShNUhqKGoC3GYEOfsSKvGRMIRxD
aNc9PIrFsmbVkJq3MQbFvuJtMgamHvm566qjuL++gmNQ0PAYid/kD3n16qIfKtJw
LnvnvJO7bVPiSHyMEAc4/2ayd2F+4OqMPKq0pPbzlUoSB239jLKJz9CgYXfIWHSw
1CM69106yqLbnQneXUQtkPGBzVeS+n68UARjNN9rkxi+azayOeSsJDa38O+2HBNX
k7besvjihbdzorg1qkXy4J02oW9UivFyVm4uiMVRQkQVlO6jxTiWm05OWgtH8wY2
SXcwvHE35absIQh1/OZhFj931dmRl4QKbNQCTXTAFO39OfuD8l4UoQSwC+n+7o/h
bguyCLNhZglqsQY6ZZZZwPA1/cnaKI0aEYdwgQqomnUdnjqGBQCe24DWJfncBZ4n
WUx2OVvq+aWh2IMP0f/fMBH5hc8zSPXKbWQULHpYT9NLCEnFlWQaYw55PfWzjMpY
rZxCRXluDocZXFSxZba/jJvcE+kNb7gu3GduyYsRtYQUigAZcIN5kZeR1Bonvzce
MgfYFGM8KEyvAgMBAAGjYzBhMA4GA1UdDwEB/wQEAwIBBjAPBgNVHRMBAf8EBTAD
AQH/MB0GA1UdDgQWBBSubAWjkxPioufi1xzWx/B/yGdToDAfBgNVHSMEGDAWgBSu
bAWjkxPioufi1xzWx/B/yGdToDANBgkqhkiG9w0BAQwFAAOCAgEAgyXt6NH9lVLN
nsAEoJFp5lzQhN7craJP6Ed41mWYqVuoPId8AorRbrcWc+ZfwFSY1XS+wc3iEZGt
Ixg93eFyRJa0lV7Ae46ZeBZDE1ZXs6KzO7V33EByrKPrmzU+sQghoefEQzd5Mr61
55wsTLxDKZmOMNOsIeDjHfrYBzN2VAAiKrlNIC5waNrlU/yDXNOd8v9EDERm8tLj
vUYAGm0CuiVdjaExUd1URhxN25mW7xocBFymFe944Hn+Xds+qkxV/ZoVqW/hpvvf
cDDpw+5CRu3CkwWJ+n1jez/QcYF8AOiYrg54NMMl+68KnyBr3TsTjxKM4kEaSHpz
oHdpx7Zcf4LIHv5YGygrqGytXm3ABdJ7t+uA/iU3/gKbaKxCXcPu9czc8FB10jZp
nOZ7BN9uBmm23goJSFmH63sUYHpkqmlD75HHTOwY3WzvUy2MmeFe8nI+z1TIvWfs
pA9MRf/TuTAjB0yPEL+GltmZWrSZVxykzLsViVO6LAUP5MSeGbEYNNVMnbrt9x+v
JJUEeKgDu+6B5dpffItKoZB0JaezPkvILFa9x8jvOOJckvB595yEunQtYQEgfn7R
8k8HWV+LLUNS60YMlOH1Zkd5d9VUWx+tJDfLRVpOoERIyNiwmcUVhAn21klJwGW4
5hpxbqCo8YLoRT5s1gLXCmeDBVrJpBA=
-----END CERTIFICATE-----
-----BEGIN CERTIFICATE-----
MIICWTCCAd+gAwIBAgIQZvI9r4fei7FK6gxXMQHC7DAKBggqhkjOPQQDAzBlMQsw
CQYDVQQGEwJVUzEeMBwGA1UEChMVTWljcm9zb2Z0IENvcnBvcmF0aW9uMTYwNAYD
VQQDEy1NaWNyb3NvZnQgRUNDIFJvb3QgQ2VydGlmaWNhdGUgQXV0aG9yaXR5IDIw
MTcwHhcNMTkxMjE4MjMwNjQ1WhcNNDIwNzE4MjMxNjA0WjBlMQswCQYDVQQGEwJV
UzEeMBwGA1UEChMVTWljcm9zb2Z0IENvcnBvcmF0aW9uMTYwNAYDVQQDEy1NaWNy
b3NvZnQgRUNDIFJvb3QgQ2VydGlmaWNhdGUgQXV0aG9yaXR5IDIwMTcwdjAQBgcq
hkjOPQIBBgUrgQQAIgNiAATUvD0CQnVBEyPNgASGAlEvaqiBYgtlzPbKnR5vSmZR
ogPZnZH6thaxjG7efM3beaYvzrvOcS/lpaso7GMEZpn4+vKTEAXhgShC48Zo9OYb
hGBKia/teQ87zvH2RPUBeMCjVDBSMA4GA1UdDwEB/wQEAwIBhjAPBgNVHRMBAf8E
BTADAQH/MB0GA1UdDgQWBBTIy5lycFIM+Oa+sgRXKSrPQhDtNTAQBgkrBgEEAYI3
FQEEAwIBADAKBggqhkjOPQQDAwNoADBlAjBY8k3qDPlfXu5gKcs68tvWMoQZP3zV
L8KxzJOuULsJMsbG7X7JNpQS5GiFBqIb0C8CMQCZ6Ra0DvpWSNSkMBaReNtUjGUB
iudQZsIxtzm6uBoiB078a1QWIP8rtedMDE2mT3M=
-----END CERTIFICATE-----
-----BEGIN CERTIFICATE-----
MIIFqDCCA5CgAwIBAgIQHtOXCV/YtLNHcB6qvn9FszANBgkqhkiG9w0BAQwFADBl
MQswCQYDVQQGEwJVUzEeMBwGA1UEChMVTWljcm9zb2Z0IENvcnBvcmF0aW9uMTYw
NAYDVQQDEy1NaWNyb3NvZnQgUlNBIFJvb3QgQ2VydGlmaWNhdGUgQXV0aG9yaXR5
IDIwMTcwHhcNMTkxMjE4MjI1MTIyWhcNNDIwNzE4MjMwMDIzWjBlMQswCQYDVQQG
EwJVUzEeMBwGA1UEChMVTWljcm9zb2Z0IENvcnBvcmF0aW9uMTYwNAYDVQQDEy1N
aWNyb3NvZnQgUlNBIFJvb3QgQ2VydGlmaWNhdGUgQXV0aG9yaXR5IDIwMTcwggIi
MA0GCSqGSIb3DQEBAQUAA4ICDwAwggIKAoICAQDKW76UM4wplZEWCpW9R2LBifOZ
Nt9GkMml7Xhqb0eRaPgnZ1AzHaGm++DlQ6OEAlcBXZxIQIJTELy/xztokLaCLeX0
ZdDMbRnMlfl7rEqUrQ7eS0MdhweSE5CAg2Q1OQT85elss7YfUJQ4ZVBcF0a5toW1
HLUX6NZFndiyJrDKxHBKrmCk3bPZ7Pw71VdyvD/IybLeS2v4I2wDwAW9lcfNcztm
gGTjGqwu+UcF8ga2m3P1eDNbx6H7JyqhtJqRjJHTOoI+dkC0zVJhUXAoP8XFWvLJ
jEm7FFtNyP9nTUwSlq31/niol4fX/V4ggNyhSyL71Imtus5Hl0dVe49FyGcohJUc
aDDv70ngNXtk55iwlNpNhTs+VcQor1fznhPbRiefHqJeRIOkpcrVE7NLP8TjwuaG
YaRSMLl6IE9vDzhTyzMMEyuP1pq9KsgtsRx9S1HKR9FIJ3Jdh+vVReZIZZ2vUpC6
W6IYZVcSn2i51BVrlMRpIpj0M+Dt+VGOQVDJNE92kKz8OMHY4Xu54+OU4UZpyw4K
UGsTuqwPN1q3ErWQgR5WrlcihtnJ0tHXUeOrO8ZV/R4O03QK0dqq6mm4lyiPSMQH
+FJDOvTKVTUssKZqwJz58oHhEmrARdlns87/I6KJClTUFLkqqNfs+avNJVgyeY+Q
W5g5xAgGwax/Dj0ApQIDAQABo1QwUjAOBgNVHQ8BAf8EBAMCAYYwDwYDVR0TAQH/
BAUwAwEB/zAdBgNVHQ4EFgQUCctZf4aycI8awznjwNnpv7tNsiMwEAYJKwYBBAGC
NxUBBAMCAQAwDQYJKoZIhvcNAQEMBQADggIBAKyvPl3CEZaJjqPnktaXFbgToqZC
LgLNFgVZJ8og6Lq46BrsTaiXVq5lQ7GPAJtSzVXNUzltYkyLDVt8LkS/gxCP81OC
gMNPOsduET/m4xaRhPtthH80dK2Jp86519efhGSSvpWhrQlTM93uCupKUY5vVau6
tZRGrox/2KJQJWVggEbbMwSubLWYdFQl3JPk+ONVFT24bcMKpBLBaYVu32TxU5nh
SnUgnZUP5NbcA/FZGOhHibJXWpS2qdgXKxdJ5XbLwVaZOjex/2kskZGT4d9Mozd2
TaGf+G0eHdP67Pv0RR0Tbc/3WeUiJ3IrhvNXuzDtJE3cfVa7o7P4NHmJweDyAmH3
pvwPuxwXC65B2Xy9J6P9LjrRk5Sxcx0ki69bIImtt2dmefU6xqaWM/5TkshGsRGR
xpl/j8nWZjEgQRCHLQzWwa80mMpkg/sTV9HB8Dx6jKXB/ZUhoHHBk2dxEuqPiApp
GWSZI1b7rCoucL5mxAyE7+WL85MB+GqQk2dLsmijtWKP6T+MejteD+eMuMZ87zf9
dOLITzNy4ZQ5bb0Sr74MTnB8G2+NszKTc0QWbej09+CVgI+WXTik9KveCjCHk9hN
AHFiRSdLOkKEW39lt2c0Ui2cFmuqqNh7o0JMcccMyj6D5KbvtwEwXlGjefVwaaZB
RA+GsCyRxj3qrg+E
-----END CERTIFICATE-----
-----BEGIN CERTIFICATE-----
MIICGzCCAaGgAwIBAgIQQdKd0XLq7qeAwSxs6S+HUjAKBggqhkjOPQQDAzBPMQsw
CQYDVQQGEwJVUzEpMCcGA1UEChMgSW50ZXJuZXQgU2VjdXJpdHkgUmVzZWFyY2gg
R3JvdXAxFTATBgNVBAMTDElTUkcgUm9vdCBYMjAeFw0yMDA5MDQwMDAwMDBaFw00
MDA5MTcxNjAwMDBaME8xCzAJBgNVBAYTAlVTMSkwJwYDVQQKEyBJbnRlcm5ldCBT
ZWN1cml0eSBSZXNlYXJjaCBHcm91cDEVMBMGA1UEAxMMSVNSRyBSb290IFgyMHYw
EAYHKoZIzj0CAQYFK4EEACIDYgAEzZvVn4CDCuwJSvMWSj5cz3es3mcFDR0HttwW
+1qLFNvicWDEukWVEYmO6gbf9yoWHKS5xcUy4APgHoIYOIvXRdgKam7mAHf7AlF9
ItgKbppbd9/w+kHsOdx1ymgHDB/qo0IwQDAOBgNVHQ8BAf8EBAMCAQYwDwYDVR0T
AQH/BAUwAwEB/zAdBgNVHQ4EFgQUfEKWrt5LSDv6kviejM9ti6lyN5UwCgYIKoZI
zj0EAwMDaAAwZQIwe3lORlCEwkSHRhtFcP9Ymd70/aTSVaYgLXTWNLxBo1BfASdW
tL4ndQavEi51mI38AjEAi/V3bNTIZargCyzuFJ0nN6T5U6VR5CmD1/iQMVtCnwr1
/q4AaOeMSQ+2b1tbFfLn
-----END CERTIFICATE-----
-----BEGIN CERTIFICATE-----
MIIFVzCCAz+gAwIBAgINAgPlk28xsBNJiGuiFzANBgkqhkiG9w0BAQwFADBHMQsw
CQYDVQQGEwJVUzEiMCAGA1UEChMZR29vZ2xlIFRydXN0IFNlcnZpY2VzIExMQzEU
MBIGA1UEAxMLR1RTIFJvb3QgUjEwHhcNMTYwNjIyMDAwMDAwWhcNMzYwNjIyMDAw
MDAwWjBHMQswCQYDVQQGEwJVUzEiMCAGA1UEChMZR29vZ2xlIFRydXN0IFNlcnZp
Y2VzIExMQzEUMBIGA1UEAxMLR1RTIFJvb3QgUjEwggIiMA0GCSqGSIb3DQEBAQUA
A4ICDwAwggIKAoICAQC2EQKLHuOhd5s73L+UPreVp0A8of2C+X0yBoJx9vaMf/vo
27xqLpeXo4xL+Sv2sfnOhB2x+cWX3u+58qPpvBKJXqeqUqv4IyfLpLGcY9vXmX7w
Cl7raKb0xlpHDU0QM+NOsROjyBhsS+z8CZDfnWQpJSMHobTSPS5g4M/SCYe7zUjw
TcLCeoiKu7rPWRnWr4+wB7CeMfGCwcDfLqZtbBkOtdh+JhpFAz2weaSUKK0Pfybl
qAj+lug8aJRT7oM6iCsVlgmy4HqMLnXWnOunVmSPlk9orj2XwoSPwLxAwAtcvfaH
szVsrBhQf4TgTM2S0yDpM7xSma8ytSmzJSq0SPly4cpk9+aCEI3oncKKiPo4Zor8
Y/kB+Xj9e1x3+naH+uzfsQ55lVe0vSbv1gHR6xYKu44LtcXFilWr06zqkUspzBmk
MiVOKvFlRNACzqrOSbTqn3yDsEB750Orp2yjj32JgfpMpf/VjsPOS+C12LOORc92
wO1AK/1TD7Cn1TsNsYqiA94xrcx36m97PtbfkSIS5r762DL8EGMUUXLeXdYWk70p
aDPvOmbsB4om3xPXV2V4J95eSRQAogB/mqghtqmxlbCluQ0WEdrHbEg8QOB+DVrN
VjzRlwW5y0vtOUucxD/SVRNuJLDWcfr0wbrM7Rv1/oFB2ACYPTrIrnqYNxgFlQID
AQABo0IwQDAOBgNVHQ8BAf8EBAMCAYYwDwYDVR0TAQH/BAUwAwEB/zAdBgNVHQ4E
FgQU5K8rJnEaK0gnhS9SZizv8IkTcT4wDQYJKoZIhvcNAQEMBQADggIBAJ+qQibb
C5u+/x6Wki4+omVKapi6Ist9wTrYggoGxval3sBOh2Z5ofmmWJyq+bXmYOfg6LEe
QkEzCzc9zolwFcq1JKjPa7XSQCGYzyI0zzvFIoTgxQ6KfF2I5DUkzps+GlQebtuy
h6f88/qBVRRiClmpIgUxPoLW7ttXNLwzldMXG+gnoot7TiYaelpkttGsN/H9oPM4
7HLwEXWdyzRSjeZ2axfG34arJ45JK3VmgRAhpuo+9K4l/3wV3s6MJT/KYnAK9y8J
ZgfIPxz88NtFMN9iiMG1D53Dn0reWVlHxYciNuaCp+0KueIHoI17eko8cdLiA6Ef
MgfdG+RCzgwARWGAtQsgWSl4vflVy2PFPEz0tv/bal8xa5meLMFrUKTX5hgUvYU/
Z6tGn6D/Qqc6f1zLXbBwHSs09dR2CQzreExZBfMzQsNhFRAbd03OIozUhfJFfbdT
6u9AWpQKXCBfTkBdYiJ23//OYb2MI3jSNwLgjt7RETeJ9r/tSQdirpLsQBqvFAnZ
0E6yove+7u7Y/9waLd64NnHi/Hm3lCXRSHNboTXns5lndcEZOitHTtNCjv0xyBZm
2tIMPNuzjsmhDYAPexZ3FL//2wmUspO8IFgV6dtxQ/PeEMMA3KgqlbbC1j+Qa3bb
bP6MvPJwNQzcmRk13NfIRmPVNnGuV/u3gm3c
-----END CERTIFICATE-----
-----BEGIN CERTIFICATE-----
MIICCTCCAY6gAwIBAgINAgPluILrIPglJ209ZjAKBggqhkjOPQQDAzBHMQswCQYD
VQQGEwJVUzEiMCAGA1UEChMZR29vZ2xlIFRydXN0IFNlcnZpY2VzIExMQzEUMBIG
A1UEAxMLR1RTIFJvb3QgUjMwHhcNMTYwNjIyMDAwMDAwWhcNMzYwNjIyMDAwMDAw
WjBHMQswCQYDVQQGEwJVUzEiMCAGA1UEChMZR29vZ2xlIFRydXN0IFNlcnZpY2Vz
IExMQzEUMBIGA1UEAxMLR1RTIFJvb3QgUjMwdjAQBgcqhkjOPQIBBgUrgQQAIgNi
AAQfTzOHMymKoYTey8chWEGJ6ladK0uFxh1MJ7x/JlFyb+Kf1qPKzEUURout736G
jOyxfi//qXGdGIRFBEFVbivqJn+7kAHjSxm65FSWRQmx1WyRRK2EE46ajA2ADDL2
4CejQjBAMA4GA1UdDwEB/wQEAwIBhjAPBgNVHRMBAf8EBTADAQH/MB0GA1UdDgQW
BBTB8Sa6oC2uhYHP0/EqEr24Cmf9vDAKBggqhkjOPQQDAwNpADBmAjEA9uEglRR7
VKOQFhG/hMjqb2sXnh5GmCCbn9MN2azTL818+FsuVbu/3ZL3pAzcMeGiAjEA/Jdm
ZuVDFhOD3cffL74UOO0BzrEXGhF16b0DjyZ+hOXJYKaV11RZt+cRLInUue4X
-----END CERTIFICATE-----
-----BEGIN CERTIFICATE-----
MIICCTCCAY6gAwIBAgINAgPlwGjvYxqccpBQUjAKBggqhkjOPQQDAzBHMQswCQYD
VQQGEwJVUzEiMCAGA1UEChMZR29vZ2xlIFRydXN0IFNlcnZpY2VzIExMQzEUMBIG
A1UEAxMLR1RTIFJvb3QgUjQwHhcNMTYwNjIyMDAwMDAwWhcNMzYwNjIyMDAwMDAw
WjBHMQswCQYDVQQGEwJVUzEiMCAGA1UEChMZR29vZ2xlIFRydXN0IFNlcnZpY2Vz
IExMQzEUMBIGA1UEAxMLR1RTIFJvb3QgUjQwdjAQBgcqhkjOPQIBBgUrgQQAIgNi
AATzdHOnaItgrkO4NcWBMHtLSZ37wWHO5t5GvWvVYRg1rkDdc/eJkTBa6zzuhXyi
QHY7qca4R9gq55KRanPpsXI5nymfopjTX15YhmUPoYRlBtHci8nHc8iMai/lxKvR
HYqjQjBAMA4GA1UdDwEB/wQEAwIBhjAPBgNVHRMBAf8EBTADAQH/MB0GA1UdDgQW
BBSATNbrdP9JNqPV2Py1PsVq8JQdjDAKBggqhkjOPQQDAwNpADBmAjEA6ED/g94D
9J+uHXqnLrmvT/aDHQ4thQEd0dlq7A/Cr8deVl5c1RxYIigL9zC2L7F8AjEA8GE8
p/SgguMh1YQdc4acLa/KNJvxn7kjNuK8YAOdgLOaVsjh4rsUecrNIdSUtUlD
-----END CERTIFICATE-----
-----BEGIN CERTIFICATE-----
MIICGTCCAZ+gAwIBAgIQCeCTZaz32ci5PhwLBCou8zAKBggqhkjOPQQDAzBOMQsw
CQYDVQQGEwJVUzEXMBUGA1UEChMORGlnaUNlcnQsIEluYy4xJjAkBgNVBAMTHURp
Z2lDZXJ0IFRMUyBFQ0MgUDM4NCBSb290IEc1MB4XDTIxMDExNTAwMDAwMFoXDTQ2
MDExNDIzNTk1OVowTjELMAkGA1UEBhMCVVMxFzAVBgNVBAoTDkRpZ2lDZXJ0LCBJ
bmMuMSYwJAYDVQQDEx1EaWdpQ2VydCBUTFMgRUNDIFAzODQgUm9vdCBHNTB2MBAG
ByqGSM49AgEGBSuBBAAiA2IABMFEoc8Rl1Ca3iOCNQfN0MsYndLxf3c1TzvdlHJS
7cI7+Oz6e2tYIOyZrsn8aLN1udsJ7MgT9U7GCh1mMEy7H0cKPGEQQil8pQgO4CLp
0zVozptjn4S1mU1YoI71VOeVyaNCMEAwHQYDVR0OBBYEFMFRRVBZqz7nLFr6ICIS
B4CIfBFqMA4GA1UdDwEB/wQEAwIBhjAPBgNVHRMBAf8EBTADAQH/MAoGCCqGSM49
BAMDA2gAMGUCMQCJao1H5+z8blUD2WdsJk6Dxv3J+ysTvLd6jLRl0mlpYxNjOyZQ
LgGheQaRnUi/wr4CMEfDFXuxoJGZSZOoPHzoRgaLLPIxAJSdYsiJvRmEFOml+wG4
DXZDjC5Ty3zfDBeWUA==
-----END CERTIFICATE-----
-----BEGIN CERTIFICATE-----
MIIFZjCCA06gAwIBAgIQCPm0eKj6ftpqMzeJ3nzPijANBgkqhkiG9w0BAQwFADBN
MQswCQYDVQQGEwJVUzEXMBUGA1UEChMORGlnaUNlcnQsIEluYy4xJTAjBgNVBAMT
HERpZ2lDZXJ0IFRMUyBSU0E0MDk2IFJvb3QgRzUwHhcNMjEwMTE1MDAwMDAwWhcN
NDYwMTE0MjM1OTU5WjBNMQswCQYDVQQGEwJVUzEXMBUGA1UEChMORGlnaUNlcnQs
IEluYy4xJTAjBgNVBAMTHERpZ2lDZXJ0IFRMUyBSU0E0MDk2IFJvb3QgRzUwggIi
MA0GCSqGSIb3DQEBAQUAA4ICDwAwggIKAoICAQCz0PTJeRGd/fxmgefM1eS87IE+
ajWOLrfn3q/5B03PMJ3qCQuZvWxX2hhKuHisOjmopkisLnLlvevxGs3npAOpPxG0
2C+JFvuUAT27L/gTBaF4HI4o4EXgg/RZG5Wzrn4DReW+wkL+7vI8toUTmDKdFqgp
wgscONyfMXdcvyej/Cestyu9dJsXLfKB2l2w4SMXPohKEiPQ6s+d3gMXsUJKoBZM
pG2T6T867jp8nVid9E6P/DsjyG244gXazOvswzH016cpVIDPRFtMbzCe88zdH5RD
nU1/cHAN1DrRN/BsnZvAFJNY781BOHW8EwOVfH/jXOnVDdXifBBiqmvwPXbzP6Po
sMH976pXTayGpxi0KcEsDr9kvimM2AItzVwv8n/vFfQMFawKsPHTDU9qTXeXAaDx
Zre3zu/O7Oyldcqs4+Fj97ihBMi8ez9dLRYiVu1ISf6nL3kwJZu6ay0/nTvEF+cd
Lvvyz6b84xQslpghjLSR6Rlgg/IwKwZzUNWYOwbpx4oMYIwo+FKbbuH2TbsGJJvX
KyY//SovcfXWJL5/MZ4PbeiPT02jP/816t9JXkGPhvnxd3lLG7SjXi/7RgLQZhNe
XoVPzthwiHvOAbWWl9fNff2C+MIkwcoBOU+NosEUQB+cZtUMCUbW8tDRSHZWOkPL
tgoRObqME2wGtZ7P6wIDAQABo0IwQDAdBgNVHQ4EFgQUUTMc7TZArxfTJc1paPKv
TiM+s0EwDgYDVR0PAQH/BAQDAgGGMA8GA1UdEwEB/wQFMAMBAf8wDQYJKoZIhvcN
AQEMBQADggIBAGCmr1tfV9qJ20tQqcQjNSH/0GEwhJG3PxDPJY7Jv0Y02cEhJhxw
GXIeo8mH/qlDZJY6yFMECrZBu8RHANmfGBg7sg7zNOok992vIGCukihfNudd5N7H
PNtQOa27PShNlnx2xlv0wdsUpasZYgcYQF+Xkdycx6u1UQ3maVNVzDl92sURVXLF
O4uJ+DQtpBflF+aZfTCIITfNMBc9uPK8qHWgQ9w+iUuQrm0D4ByjoJYJu32jtyoQ
REtGBzRj7TG5BO6jm5qu5jF49OokYTurWGT/u4cnYiWB39yhL/btp/96j1EuMPik
AdKFOV8BmZZvWltwGUb+hmA+rYAQCd05JS9Yf7vSdPD3Rh9GOUrYU9DzLjtxpdRv
/PNn5AeP3SYZ4Y1b+qOTEZvpyDrDVWiakuFSdjjo4bq9+0/V77PnSIMx8IIh47a+
p6tv75/fTM8BuGJqIz3nCU2AG3swpMPdB380vqQmsvZB6Akd4yCYqjdP//fx4ilw
MUc/dNAUFvohigLVigmUdy7yWSiLfFCSCmZ4OIN1xLVaqBHG5cGdZlXPU8Sv13WF
qUITVuwhd4GTWgzqltlJyqEI8pc7bZsEGCREjnwB8twl2F6GmrE52/WRMmrRpnCK
ovfepEWFJqgejF0pW8hL2JpqA15w8oVPbEtoL8pU9ozaMv7Da4M/OMZ+
-----END CERTIFICATE-----
-----BEGIN CERTIFICATE-----
MIICOjCCAcGgAwIBAgIQQvLM2htpN0RfFf51KBC49DAKBggqhkjOPQQDAzBfMQsw
CQYDVQQGEwJHQjEYMBYGA1UEChMPU2VjdGlnbyBMaW1pdGVkMTYwNAYDVQQDEy1T
ZWN0aWdvIFB1YmxpYyBTZXJ2ZXIgQXV0aGVudGljYXRpb24gUm9vdCBFNDYwHhcN
MjEwMzIyMDAwMDAwWhcNNDYwMzIxMjM1OTU5WjBfMQswCQYDVQQGEwJHQjEYMBYG
A1UEChMPU2VjdGlnbyBMaW1pdGVkMTYwNAYDVQQDEy1TZWN0aWdvIFB1YmxpYyBT
ZXJ2ZXIgQXV0aGVudGljYXRpb24gUm9vdCBFNDYwdjAQBgcqhkjOPQIBBgUrgQQA
IgNiAAR2+pmpbiDt+dd34wc7qNs9Xzjoq1WmVk/WSOrsfy2qw7LFeeyZYX8QeccC
WvkEN/U0NSt3zn8gj1KjAIns1aeibVvjS5KToID1AZTc8GgHHs3u/iVStSBDHBv+
6xnOQ6OjQjBAMB0GA1UdDgQWBBTRItpMWfFLXyY4qp3W7usNw/upYTAOBgNVHQ8B
Af8EBAMCAYYwDwYDVR0TAQH/BAUwAwEB/zAKBggqhkjOPQQDAwNnADBkAjAn7qRa
qCG76UeXlImldCBteU/IvZNeWBj7LRoAasm4PdCkT0RHlAFWovgzJQxC36oCMB3q
4S6ILuH5px0CMk7yn2xVdOOurvulGu7t0vzCAxHrRVxgED1cf5kDW21USAGKcw==
-----END CERTIFICATE-----
-----BEGIN CERTIFICATE-----
MIIFijCCA3KgAwIBAgIQdY39i658BwD6qSWn4cetFDANBgkqhkiG9w0BAQwFADBf
MQswCQYDVQQGEwJHQjEYMBYGA1UEChMPU2VjdGlnbyBMaW1pdGVkMTYwNAYDVQQD
Ey1TZWN0aWdvIFB1YmxpYyBTZXJ2ZXIgQXV0aGVudGljYXRpb24gUm9vdCBSNDYw
HhcNMjEwMzIyMDAwMDAwWhcNNDYwMzIxMjM1OTU5WjBfMQswCQYDVQQGEwJHQjEY
MBYGA1UEChMPU2VjdGlnbyBMaW1pdGVkMTYwNAYDVQQDEy1TZWN0aWdvIFB1Ymxp
YyBTZXJ2ZXIgQXV0aGVudGljYXRpb24gUm9vdCBSNDYwggIiMA0GCSqGSIb3DQEB
AQUAA4ICDwAwggIKAoICAQCTvtU2UnXYASOgHEdCSe5jtrch/cSV1UgrJnwUUxDa
ef0rty2k1Cz66jLdScK5vQ9IPXtamFSvnl0xdE8H/FAh3aTPaE8bEmNtJZlMKpnz
SDBh+oF8HqcIStw+KxwfGExxqjWMrfhu6DtK2eWUAtaJhBOqbchPM8xQljeSM9xf
iOefVNlI8JhD1mb9nxc4Q8UBUQvX4yMPFF1bFOdLvt30yNoDN9HWOaEhUTCDsG3X
ME6WW5HwcCSrv0WBZEMNvSE6Lzzpng3LILVCJ8zab5vuZDCQOc2TZYEhMbUjUDM3
IuM47fgxMMxF/mL50V0yeUKH32rMVhlATc6qu/m1dkmU8Sf4kaWD5QazYw6A3OAS
VYCmO2a0OYctyPDQ0RTp5A1NDvZdV3LFOxxHVp3i1fuBYYzMTYCQNFu31xR13NgE
SJ/AwSiItOkcyqex8Va3e0lMWeUgFaiEAin6OJRpmkkGj80feRQXEgyDet4fsZfu
+Zd4KKTIRJLpfSYFplhym3kT2BFfrsU4YjRosoYwjviQYZ4ybPUHNs2iTG7sijbt
8uaZFURww3y8nDnAtOFr94MlI1fZEoDlSfB1D++N6xybVCi0ITz8fAr/73trdf+L
HaAZBav6+CuBQug4urv7qv094PPK306Xlynt8xhW6aWWrL3DkJiy4Pmi1KZHQ3xt
zwIDAQABo0IwQDAdBgNVHQ4EFgQUVnNYZJX5khqwEioEYnmhQBWIIUkwDgYDVR0P
AQH/BAQDAgGGMA8GA1UdEwEB/wQFMAMBAf8wDQYJKoZIhvcNAQEMBQADggIBAC9c
mTz8Bl6MlC5w6tIyMY208FHVvArzZJ8HXtXBc2hkeqK5Duj5XYUtqDdFqij0lgVQ
YKlJfp/imTYpE0RHap1VIDzYm/EDMrraQKFz6oOht0SmDpkBm+S8f74TlH7Kph52
gDY9hAaLMyZlbcp+nv4fjFg4exqDsQ+8FxG75gbMY/qB8oFM2gsQa6H61SilzwZA
Fv97fRheORKkU55+MkIQpiGRqRxOF3yEvJ+M0ejf5lG5Nkc/kLnHvALcWxxPDkjB
JYOcCj+esQMzEhonrPcibCTRAUH4WAP+JWgiH5paPHxsnnVI84HxZmduTILA7rpX
DhjvLpr3Etiga+kFpaHpaPi8TD8SHkXoUsCjvxInebnMMTzD9joiFgOgyY9mpFui
TdaBJQbpdqQACj7LzTWb4OE4y2BThihCQRxEV+ioratF4yUQvNs+ZUH7G6aXD+u5
dHn5HrwdVw1Hr8Mvn4dGp+smWg9WY7ViYG4A++MnESLn/pmPNPW56MORcr3Ywx65
LvKRRFHQV80MNNVIIb/bE/FmJUNS0nAiNs2fxBx1IK1jcmMGDw4nztJqDby1ORrp
0XZ60Vzk50lJLVU3aPAaOpg+VBeHVOmmJ1CJeyAvP/+/oYtKR5j/K3tJPsMpRmAY
QqszKbrAKbkTidOIijlBO8n9pu0f9GBj39ItVQGL
-----END CERTIFICATE-----
QFM_ROOTS
}

main "$@"
