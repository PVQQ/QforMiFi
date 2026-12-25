#!/bin/sh
# Install or update QforT9 on a Franklin T9.
# Run it on a computer connected to the T9's Wi-Fi. It asks for your ss:// link,
# then for the T9's SSH password.
#
#   sh install.sh ['ss://...']
#
# Set T9_HOST if the T9 is not at 192.168.0.1.

url=https://codeload.github.com/PVQQ/QforT9/tar.gz/refs/heads/main
host=${T9_HOST:-192.168.0.1}

say() { echo "QforT9: $*"; }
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
            if (server !~ /^[A-Za-z0-9.:-]+$/ || port !~ /^[0-9]+$/ || method == "" || password == "")
                fail("the link is incomplete or damaged")
            if (method !~ /^(aes-(128|256)-gcm|chacha20-ietf-poly1305|2022-blake3-(aes-(128|256)-gcm|chacha20-poly1305))$/)
                fail("the encryption method is not supported. Use chacha20-ietf-poly1305.")
            if (password ~ /[\047\001-\037]/) fail("the password contains a character that is not supported")
            print "SERVER=\047" server "\047"
            print "PORT=\047" port "\047"
            print "METHOD=\047" method "\047"
            print "PASSWORD=\047" password "\047"
        }
        END { if (!NR) { print "no link"; exit 1 } exit bad }'
}

fetch() {
    if command -v curl >/dev/null; then curl -fsSL "$url"; else wget -qO- "$url"; fi
}

# Runs on the T9, from the unpacked package. An update keeps the lists, and the
# settings that are not in the link.
setup() {
    cat <<'EOF'
set -e
umask 077
base=/data/qfort9
if [ -d /data/t9proxy ]; then
    echo "Remove the older t9proxy first: /data/t9proxy/t9proxy uninstall; rm -r /data/t9proxy"
    exit 1
fi
cd "$(dirname "$0")/qfort9"
gzip -t sslocal.gz
mkdir -p $base
trap 'rm -f $base/*.new' EXIT
trap 'exit 1' HUP INT TERM
[ ! -s $base/settings.conf ] || cp $base/settings.conf settings.conf
if [ -f server.new ]; then
    awk '{ key = $0; sub(/=.*/, "", key) }
         NR == FNR { new[key] = $0; next }
         key in new { if (!done[key]++) print new[key]; next }
         { print }
         END { for (key in new) if (!done[key]) print new[key] }' server.new settings.conf >settings.new
    mv settings.new settings.conf
    rm server.new
fi
for f in *; do
    case $f in direct.txt|proxy.txt) [ ! -f $base/$f ] || continue ;; esac
    if cmp -s $f $base/$f; then continue; fi
    # /data has no room for two copies. The running proxy uses a copy in memory.
    if [ $f = sslocal.gz ]; then rm -f $base/$f; fi
    cp $f $base/$f.new
    sync
    mv $base/$f.new $base/$f
done
chmod 755 $base/qfort9
$base/qfort9 install </dev/null
EOF
}

# Unpacks the package on the T9 and runs the setup. Keep it short: old SSH
# servers refuse commands over 1024 bytes.
unpack='umask 077; new=/run/qfort9.new; rm -rf $new
mkdir $new && tar -xf - -C $new && sh $new/setup
result=$?; rm -rf $new; exit $result'

main() {
    # On the T9 itself, there is no need for SSH, and only /run has room.
    if cat /proc/device-tree/model /proc/cpuinfo 2>/dev/null | grep -qE 'R717|MDM9207'; then here=1 TMPDIR=/run
    else here=''; command -v ssh >/dev/null || die "ssh is missing on this computer"; fi

    link=${1:-}
    if [ -z "$link" ] && { true </dev/tty; } 2>/dev/null; then
        echo "Paste your Shadowsocks link (ss://...) and press Enter."
        echo "To update and keep the server you already set, just press Enter."
        printf '> '
        read -r link </dev/tty
    fi

    umask 077
    tmp=$(mktemp -d "${TMPDIR:-/tmp}/qfort9.XXXXXX") || die "cannot create a temporary folder"
    trap 'rm -rf "${tmp:?}"' EXIT
    trap 'exit 1' HUP INT TERM

    mkdir "$tmp/qfort9"
    if [ -n "$link" ]; then
        printf '%s\n' "$link" | read_link >"$tmp/qfort9/server.new" || die "$(cat "$tmp/qfort9/server.new")"
    fi

    # Use the files next to this script if there are any, otherwise download them.
    src=$(dirname "$0")
    if [ ! -f "$0" ] || [ ! -f "$src/qfort9/sslocal.gz" ]; then
        say "downloading"
        mkdir "$tmp/src"
        fetch >"$tmp/src.tgz" || die "the download failed"
        gzip -dc "$tmp/src.tgz" | tar -xf - -C "$tmp/src" || die "the download is damaged"
        rm -f "$tmp/src.tgz"
        src=$(echo "$tmp"/src/*)
    fi
    gzip -t "$src/qfort9/sslocal.gz" || die "the files are damaged. Download them again."
    cp "$src"/qfort9/* "$tmp/qfort9/" || die "cannot copy the files"

    setup >"$tmp/setup"

    if [ -n "$here" ]; then
        sh "$tmp/setup"
    else
        say "connecting to the T9 at $host. Enter its SSH password if asked."
        # Old SSH servers need the two older algorithms.
        COPYFILE_DISABLE=1 tar -cf - -C "$tmp" setup qfort9 |
            ssh -o HostKeyAlgorithms=+ssh-rsa -o KexAlgorithms=+diffie-hellman-group14-sha1 "root@$host" "$unpack"
    fi || die "not installed, see above"
}

main "$@"
