#!/bin/sh
# QforMiFi installer for a computer on hotspot Wi-Fi or a local root shell.
# MIFI_MODEL, MIFI_HOST, MIFI_LAN and MIFI_BOOT are optional overrides.
# sh install.sh [--local] [--check] [--stdin | 'ss://...' | 'vless://...']
# sh install.sh [--local] --wizard

url=https://github.com/PVQQ/QforMiFi/releases/download/v1.4.0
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
    if command -v curl >/dev/null; then curl -fsSL "$url/$1"; else wget -qO- "$url/$1"; fi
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
$base/qformifi install </dev/null >>$log 2>&1
# Emit a new, device-specific password only on the authenticated terminal.
# Management is optional: a firmware limitation must not break working traffic.
if ! "$base/qformifi" web activate; then
    echo "Web unavailable. Check LAN, ports and space. Run $base/qformifi web reset."
fi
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
# itself came in on stdin. Restore the terminal on interrupts and errors.
cleanup_install() {
    result=$?
    if [ -n "$tty_mode" ]; then stty "$tty_mode" </dev/tty; fi
    if [ "$result" = 8 ] && [ -d "$tmp/old" ]; then
        rm -rf "${tmp:?}/qformifi" "$tmp/setup" "$tmp/log" "$tmp/src" "$tmp/SHA256SUMS"
    else
        rm -rf "${tmp:?}"
    fi
}

prompt_link() {
    if tty_mode=$(stty -g </dev/tty 2>/dev/null); then
        stty -echo </dev/tty || die "cannot disable terminal echo"
    else
        tty_mode=''
        [ -z "$wizard" ] || die "Cannot hide input. Use --stdin. / 无法隐藏输入，请改用 --stdin。"
        echo "Warning: input will be visible. Use --stdin to read from a private file."
    fi
    printf '> '
    IFS= read -r link </dev/tty || die "cannot read a link"
    if [ -n "$tty_mode" ]; then
        stty "$tty_mode" </dev/tty || die "cannot restore terminal"
        tty_mode=''
        echo
    fi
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
    wizard_text "Paste one ss:// or vless:// link (hidden)." "请粘贴一条 ss:// 或 vless:// 链接（输入隐藏）。"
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
    tty_mode=''
    trap cleanup_install EXIT
    trap 'exit 1' HUP INT TERM

    mkdir "$tmp/qformifi" || die "cannot create staging folder"
    if [ -z "$wizard$node" ] && [ "$action" = install ] && [ "$#" = 0 ] && { true </dev/tty; } 2>/dev/null; then
        echo "Paste a Shadowsocks or VLESS REALITY Vision link and press Enter."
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
        fetch SHA256SUMS >"$tmp/SHA256SUMS" || die "cannot download SHA256SUMS"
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
        fetch "$archive" >"$tmp/src.tgz" || die "the download failed"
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
    for f in qformifi device.sh panel.sh web.sh web-api.sh insights.sh nodes.sh snapshot.sh mifiweb.gz LICENSE.mbedtls settings.conf proxy.txt direct.txt probe6.gz LICENSE.musl README.txt LICENSE.domain-list-community $engines; do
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

main "$@"
