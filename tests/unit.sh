#!/bin/sh
# Checks how links, settings and lists are read. Needs no root and no network.
# Usage: tests/unit.sh, or for another shell and awk: SH='busybox sh' AWK='busybox awk' tests/unit.sh
cd "$(dirname "$0")/.." || exit 1
SH=${SH:-sh} AWK=${AWK:-awk}
tmp=$(mktemp -d) || exit 1
trap 'rm -r "${tmp:?}"' EXIT
mkdir "$tmp/base" "$tmp/run"
bad=0

is() {
    if [ "$2" = "$3" ]; then return; fi
    echo "FAILED: $1"; echo "  got:    $2"; echo "  wanted: $3"; bad=1
}

# Load only the functions of a script, not the part that runs it.
functions="awk() { command $AWK \"\$@\"; }"
{ echo "$functions"; sed '/^main "\$@"/d' install.sh; } >"$tmp/install"
{ echo "$functions"; sed '/^\[ "\$(id -u)" = 0 \]/,$d' qformifi/qformifi; } >"$tmp/qformifi"

b64() { printf %s "$1" | base64 | tr -d '\n'; }
link() { printf '%s\n' "$1" | $SH -c '. "$1"; read_link' sh "$tmp/install" | tr '\n' ' ' | sed 's/ $//'; }
settings() { echo "SERVER='$1' PORT='$2' METHOD='$3' PASSWORD='$4'"; }

m=chacha20-ietf-poly1305
damaged='the link is damaged'
incomplete='the link is incomplete or damaged'
plain='only plain Shadowsocks is supported, without a plugin, TLS or other transport'
method='the encryption method is not supported. Use chacha20-ietf-poly1305.'
user=$(b64 $m:pass)

is 'usual link' "$(link "ss://$user@1.2.3.4:8388#My%20node")" "$(settings 1.2.3.4 8388 $m pass)"
is 'URL-safe base64' "$(link "ss://$(b64 "$m:p?>~yx" | tr '+/' '-_' | tr -d =)@node.example.com:443/?a=b#x")" "$(settings node.example.com 443 $m 'p?>~yx')"
is 'escaped padding' "$(link "ss://$(b64 $m:abcd | sed 's/=/%3D/g')@h.example:1")" "$(settings h.example 1 $m abcd)"
is '2022 method, IPv6' "$(link 'ss://2022-blake3-aes-256-gcm:a%2Bb%2Fc%3D%3Ad%3D@[2001:db8::1]:8888#v6')" "$(settings 2001:db8::1 8888 2022-blake3-aes-256-gcm 'a+b/c=:d=')"
is 'old form, odd password' "$(link "ss://$(b64 "$m:a@b:c%\"\\\$x&|/@192.0.2.9:8388")#old")" "$(settings 192.0.2.9 8388 $m 'a@b:c%"\$x&|/')"
is 'spaces and capitals' "$(link "  ss://$(b64 AES-256-GCM:x_y)@1.1.1.1:80 ")" "$(settings 1.1.1.1 80 aes-256-gcm x_y)"
is '3x-ui method name' "$(link "ss://$(b64 chacha20-poly1305:p)@1.2.3.4:1?type=tcp#a")" "$(settings 1.2.3.4 1 $m p)"
is 'harmless options' "$(link "ss://$user@1.2.3.4:1/?plugin=&security=none&headerType=none&type=raw")" "$(settings 1.2.3.4 1 $m pass)"
is 'port with zeros' "$(link "ss://$user@1.2.3.4:00443")" "$(settings 1.2.3.4 443 $m pass)"
for port in 0 000 65536 99999 123456789012 '' 4x3 -1; do is "port '$port'" "$(link "ss://$user@1.2.3.4:$port")" "$incomplete"; done
for query in plugin=obfs-local%3Bobfs%3Dhttp v2ray-plugin=x 'type=ws&security=tls' 'type=tcp&headerType=http' 'a=b&type=grpc'; do
    is "$query" "$(link "ss://$user@1.2.3.4:1/?$query")" "$plain"
done
for name in none xchacha20-ietf-poly1305 aes-256-cfb aes-192-gcm; do is "$name" "$(link "ss://$(b64 $name:p)@1.2.3.4:1")" "$method"; done
is 'other kind of link' "$(link vmess://abc)" 'the link must start with ss:// or vless://'
is 'not base64' "$(link 'ss://!!!@1.2.3.4:1')" "$damaged"
is 'no password' "$(link "ss://$(b64 $m)@1.2.3.4:1")" "$incomplete"
is 'no port' "$(link "ss://$user@1.2.3.4")" "$incomplete"
is 'nothing' "$(link ss://)" "$incomplete"
is 'quote in password' "$(link "ss://$(b64 "$m:it's")@1.2.3.4:1")" 'the password contains a character that is not supported'

# ---------- VLESS + REALITY + Vision links ----------

uid=00112233-4455-6677-8899-aabbccddeeff
key=AQIDBAUGBwgJCgsMDQ4PEBESExQVFhcYGRobHB0eHyA
addr="vless://$uid@node.example:00443"
opts="security=reality&flow=xtls-rprx-vision&sni=www.example.com&pbk=$key"
vision="$addr?$opts"
vsettings() {
    echo "$(settings "$1" 443 vless "$uid") SNI='www.example.com' PUBLIC_KEY='$key' SHORT_ID='$2' FINGERPRINT='$3'"
}
is 'empty short ID and default fingerprint' "$(link "$vision")" "$(vsettings node.example '' chrome)"
is 'TCP, URL escapes and mixed-case ID' \
    "$(link "$vision&type=tcp&encryption=none&fp=Firefox&sid=00Aa%32b&spx=%2F#My node")" \
    "$(vsettings node.example 00aa2b firefox)"
is 'raw IPv6, explicit empty short ID' \
    "$(link "vless://$uid@[2001:db8::1]:443/?$opts&type=raw&headerType=none&sid=&fp=safari")" \
    "$(vsettings 2001:db8::1 '' safari)"
is 'longest short ID' "$(link "$vision&sid=0102030405060708")" "$(vsettings node.example 0102030405060708 chrome)"
reject_link() {
    if printf '%s\n' "$1" | $SH -c '. "$1"; read_link' sh "$tmp/install" >"$tmp/error" 2>&1; then
        echo "FAILED: accepted $2"; bad=1
    elif grep -qE "SERVER=|PASSWORD=|$uid|$key|vless://" "$tmp/error"; then
        echo "FAILED: credentials in $2 error"; bad=1
    fi
}
for option in type=ws type=grpc type=xhttp encryption=other headerType=http spx=%2Fcustom \
    sid=0 sid=000000000000000000 sid=gg sid=%27 sid=%00 fp=ios fp=android fp=edge fp=360 fp=qq fp=randomized fp=unknown fp=%0a fp=chrome%27 \
    flow=xtls-rprx-vision security=reality %73ni=example.org path=%2F alpn=h2; do
    reject_link "$vision&$option" "VLESS option $option"
done
for invalid in 'bad@node.example:443' "$uid@node.example:0" "$uid@node.example:65536" \
    "$uid@a..b:443" "$uid@:443" "$uid@2001:db8::1:443" "$uid@host:443/path"; do
    reject_link "vless://$invalid?$opts" 'bad VLESS authority'
done
for invalid in "security=tls&flow=xtls-rprx-vision&sni=x.com&pbk=$key" \
    "security=reality&sni=www.example.com&pbk=$key" "security=reality&flow=xtls-rprx-vision&pbk=$key" \
    'security=reality&flow=xtls-rprx-vision&sni=x.com&pbk=bad' \
    "security=reality&flow=xtls-rprx-vision&sni=x%27y&pbk=$key"; do
    reject_link "$addr?$invalid" 'bad VLESS settings'
done
reject_link "${vision%A}B" 'noncanonical Base64url key'
reject_link "$vision
another" 'trailing data'

# Old SSH servers refuse longer commands.
is 'length of the remote command' "$($SH -c '. "$1"; [ ${#unpack} -lt 1000 ] && echo fine' sh "$tmp/install")" fine

# ---------- settings and lists ----------

run() { MIFI_BASE=$tmp/base MIFI_RUN=$tmp/run $SH -c '. "$0"; '"$1" "$tmp/qformifi" 2>&1; }
# Usage: with KEY=VALUE... Fills in settings.conf.
with() {
    cp qformifi/settings.conf "$tmp/base/settings.conf"
    for pair in SERVER=1.2.3.4 PASSWORD=p "$@"; do
        sed "s|^${pair%%=*}=.*|${pair%%=*}='${pair#*=}'|" "$tmp/base/settings.conf" >"$tmp/s"; mv "$tmp/s" "$tmp/base/settings.conf"
    done
}
for pair in PORT=443 PORT=65535 SERVER=node.example.com SERVER=2001:DB8::1 DNS=2606:4700:4700::1111 IPV6=auto IPV6=block IPV6=proxy DEFAULT=proxy; do
    with "$pair"; is "$pair" "$(run 'load && echo fine')" fine
done
for pair in PORT=0 PORT=65536 PORT=x PORT= SERVER= PASSWORD= SERVER=1.2.3.999 SERVER=:::: SERVER=1:2 SERVER=::1/64 SERVER=a/b DNS= DNS=1.1.1 DNS=:::: DNS=1.1.1.1/8 DNS=one IPV6= IPV6=x DEFAULT=x METHOD=A LAN=; do
    with "$pair"; is "$pair" "$(run 'load && echo fine' | grep -c 'qformifi: ERROR')" 1
done
with PORT=00443; is 'PORT=00443' "$(run 'load; write_config 127.0.0.1; sed -n "s/.*server_port\":\([^,]*\),.*/\1/p" $run/config.json')" 443
is 'default IPv6' "$(run 'load; echo "$IPV6"')" auto
is 'no IPv6 listener without kernel support' "$(grep -c ::1 "$tmp/run/config.json")" 0
is 'separate tunnel without routing lists' "$(run 'load; listener6=yes; write_config 127.0.0.1
    grep -q ::1 "$run/config.json" && grep -q 2606:4700:4700::1111 "$run/probe6.json" &&
    ! grep -q acl "$run/probe6.json" && echo ready')" ready
path6() { run 'load; ip() { case "$2" in addr) echo " inet6 '"$1"' scope global" ;; route) echo "'"$2"'" ;; esac; }; path_ipv6'; }
is 'ignore ULA' "$(path6 fd00::1/64 'default dev wan0')" ''
is 'ignore tentative address' "$(path6 '2001:db8::1/64 tentative' 'default dev wan0')" ''
is 'ignore LAN default' "$(path6 2001:db8::1/64 'default dev bridge0')" ''
is 'ignore downlink failure' "$(path6 2001:db8::1/64 'default dev wan0 linkdown')" ''
is 'ignore changing route lifetime' "$(path6 2001:db8::1/64 'default via fe80::1 dev wan0 expires 300sec')" '2001:db8::1/64 fe80::1 wan0'

: >"$tmp/base/proxy.txt"
entry() { echo "$1" >"$tmp/base/direct.txt"; run 'check_lists && echo fine'; }
for e in 1.2.3.4 0.0.0.0/0 10.0.0.0/8 ::1 :: 1:: ::/0 2001:db8::/32 2001:DB8::1/128 ::ffff:1.2.3.4 64:ff9b::1.2.3.4 1:2:3:4:5:6:7:8 1:2:3:4:5:6:7:: \
    example.com '*.Example.com' .example.com a_b.x-y.test com '# a note' 'example.com # a note'; do is "entry $e" "$(entry "$e")" fine; done
for e in :::: ::: 1:2 :1 1: 12345::1 g::1 1::2::3 1:2:3:4:5:6:7:8:9 1:2:3:4:5:6:7:8:: ::1.2.3.999 1.2.3.4:5 fe80::1%eth0 fe80::/129 ::1/ ::1/08 ::1/6/4 \
    1.2.3 1.2.3.4.5 256.1.1.1 010.0.0.1 1..2.3 1.2.3.4/33 1.2.3.4/ / example.com/24 'two words' -a.com a-.com a..com ex*mple.com; do
    is "entry $e" "$(entry "$e" | grep -c 'qformifi: ERROR')" 1
done
cp qformifi/direct.txt qformifi/proxy.txt "$tmp/base/"; is 'lists as shipped' "$(run 'check_lists && echo fine')" fine

# ---------- firewall rules ----------

# An iptables that keeps one chain in a file. MEDDLE changes the chain just before
# it is listed, like firmware that is faster than us. OLD=1 does not know -C.
cat >"$tmp/iptables" <<'EOF'
iptables() {
    shift 2; c=$run/$2 what=$1 name=$2; shift 2
    case $what in
        -N|-F) : >"$c" ;;
        -A) echo "-A $name $*" >>"$c" ;;
        -S)
            if [ "$name" = MIFI_DNS ] && [ -n "$MEDDLE" ]; then sed "$MEDDLE" "$c" >"$c.new"; mv "$c.new" "$c"; fi
            echo '-N MIFI_DNS'; cat "$c" ;;
        -X) rm -f "$c" ;;
        -C) [ -z "$OLD" ] || return 2; grep -qxF -e "-A MIFI_DNS $*" "$c" ;;
    esac
}
EOF
filled() { run '. "$run/../iptables"; '"$1"' fill iptables nat MIFI_DNS && [ -s "$run/iptables.MIFI_DNS" ] && echo saved'; }
is 'rules are saved' "$(filled '')" saved
is 'rules are saved without -C' "$(filled 'OLD=1;')" saved
is 'a rule is missing' "$(filled 'MEDDLE=1d;')" ''
is 'a rule is replaced before we look' "$(filled 'MEDDLE=s/tcp/udp/;')" ''
is 'a port is changed before we look' "$(filled 'MEDDLE=2s/60053/53/;')" ''
is 'rules swapped before snapshot' "$(filled 'MEDDLE=1h\;1d\;2G;')" ''
is 'duplicate UDP without -C' "$(filled 'OLD=1; MEDDLE=s/tcp/udp/;')" ''
is 'the next try works' "$(filled 'MEDDLE=s/tcp/udp/; fill iptables nat MIFI_DNS; MEDDLE="";')" saved

# Check two consecutive probes. Cleanup must not rely on a subshell EXIT trap.
is 'probe chains removed' "$(run '. "$run/../iptables"
    for i in 1 2; do
        test_chain iptables nat MIFI_DNS || exit 1
        for f in "$run"/MIFI_TEST_*; do [ ! -e "$f" ] || exit 1; done
    done
    echo clean')" clean
is 'failed probe removed' "$(run '. "$run/../iptables"
    populate() { return 1; }
    test_chain iptables nat MIFI_DNS && exit 1
    for f in "$run"/MIFI_TEST_*; do [ ! -e "$f" ] || exit 1; done
    echo clean')" clean
is 'probe route removed' "$(run 'route_up() { : >"$run/route"; }
    route_down() { rm "$run/route"; }
    routed() { return 0; }
    test_route -4 0.0.0.0/0 && [ ! -f "$run/route" ] && echo clean')" clean

[ $bad = 0 ] && echo "unit tests passed: $SH, $AWK"
