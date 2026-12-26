#!/bin/bash
# Test the shipped client against the official Xray server in private namespaces.
# Use a separate fresh Ubuntu runner. Requires the same tools as network.sh,
# plus OpenSSL, unzip and qemu-user. Start from the repository root with
# sudo THROWAWAY=yes bash tests/xray-network.sh
set -eo pipefail
[[ ${THROWAWAY:-} == yes && $EUID == 0 ]] || exit 2
exec > >(sed -u '/QforMiFi Web password/d')
cd "$(dirname "$0")"
repo=$(cd .. && pwd) base=/data/qformifi run=/run/qformifi
[[ ! -e $base && ! -e $run && ! -e /etc/init.d/qformifi ]] || exit 2
umask 077
tmp=$(mktemp -d)
SS=$tmp/ss
pack=$tmp/pack

# Only these pinned, checksum-verified server binaries are downloaded.
curl --retry 3 -fsSL https://github.com/XTLS/Xray-core/releases/download/v26.12.22/Xray-linux-64.zip -o "$tmp/xray.zip"
echo "70d9c5eaee8950b117c1a00ee118ae1e65d3bfd4217c7447a4b37b0cb9d7d34e  $tmp/xray.zip" | sha256sum -c -
unzip -p "$tmp/xray.zip" xray >"$tmp/server"
chmod 700 "$tmp/server"
curl --retry 3 -fsSL https://github.com/shadowsocks/shadowsocks-rust/releases/download/v1.25.0/shadowsocks-v1.25.0.x86_64-unknown-linux-musl.tar.xz -o "$tmp/ss.tar.xz"
echo "8439bf43c324b0fc273e663d0b1f8926fd8f666cbd1e0fd59b35096f0e778e92  $tmp/ss.tar.xz" | sha256sum -c -
mkdir "$SS" "$pack"
tar -xJf "$tmp/ss.tar.xz" -C "$SS" sslocal ssserver

# Reuse the exact carrier, phone, hotspot, SS server and assertion helpers.
# Require both boundaries before sourcing anything beyond the fixture.
sed -n '/^# ---------- the network ----------$/,/^# Use native executables/p' network.sh >"$tmp/topology"
tail -n 1 "$tmp/topology" | grep -q '^# Use native executables'
# shellcheck disable=SC1090
. "$tmp/topology"
cleanup() {
    rc=$?
    set +e
    if [[ $rc != 0 ]]; then
        for f in "$run/log" "$tmp"/{server,target,arm}.log; do
            if [[ -f $f ]]; then tail -n 25 "$f"; fi
        done
    fi
    if [[ -x $base/qformifi ]]; then q stop >/dev/null 2>&1; fi
    jobs -pr | xargs -r kill 2>/dev/null
    for ns in dev t9 net srv; do ip netns del "$ns"; done
    umount /data 2>/dev/null
    rm -rf "${tmp:?}"
    exit "$rc"
}
trap cleanup EXIT
mkdir -p /data
# Native x86-64 binaries need different space from ARM. Check ARM size separately.
mount -t tmpfs -o size=24m data /data
cp -a "$repo/install.sh" "$repo/qformifi" "$pack/"
gzip -9c "$SS/sslocal" >"$pack/qformifi/sslocal.gz"
gzip -9c "$repo/build/mifiweb" >"$pack/qformifi/mifiweb.gz" || exit 1
gzip -9c "$repo/build/xray-amd64" >"$pack/qformifi/xray.gz"
cc -std=c99 -O2 -Wall -Wextra -Werror "$repo/tools/probe6.c" -o "$tmp/probe6"
gzip -9c "$tmp/probe6" >"$pack/qformifi/probe6.gz"
sed -i 's/^auto_interval=60/auto_interval=5/' "$pack/qformifi/qformifi"

# Ephemeral identities and a local TLS 1.3 target. No public service is involved.
keys=$("$tmp/server" x25519)
private=$(awk '/^PrivateKey:/ {print $NF}' <<<"$keys")
public=$(awk '/^Password/ {print $NF}' <<<"$keys")
[[ ${#private} == 43 && ${#public} == 43 ]]
uuid=$("$tmp/server" uuid)
sid=1234567890abcdef
name=target.example.test
openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj "/CN=$name" -addext "subjectAltName=DNS:$name" \
    -keyout "$tmp/key" -out "$tmp/cert" 2>/dev/null
ip netns exec srv openssl s_server -accept 127.0.0.1:9443 -www -quiet -tls1_3 -groups X25519 \
    -alpn h2,http/1.1 -cert "$tmp/cert" -key "$tmp/key" >"$tmp/target.log" 2>&1 &
ip netns exec net python3 xray-net.py https "$tmp/cert" "$tmp/key" &
# Xray's server blocks documentation ranges by default. Allow only the
# simulated web subnets in this isolated namespace.
cat >"$tmp/server.json" <<JSON
{
  "log":{"loglevel":"warning"},
  "inbounds":[{
    "listen":"$srv","port":8443,"protocol":"vless",
    "settings":{"decryption":"none","clients":[{"id":"$uuid","flow":"xtls-rprx-vision"}]},
    "streamSettings":{"network":"raw","security":"reality","realitySettings":{
      "target":"127.0.0.1:9443","privateKey":"$private","serverNames":["$name"],"shortIds":["$sid"]
    }}
  }],
  "outbounds":[{"protocol":"freedom","settings":{"firewall":[
    {"action":"allow","ip":["203.0.113.0/24","2001:db8:3::/64"]}
  ]}}]
}
JSON
ip netns exec srv "$tmp/server" run -test -c "$tmp/server.json"
ip netns exec srv "$tmp/server" run -c "$tmp/server.json" >"$tmp/server.log" 2>&1 &
server_pid=$!
sleep 2
kill -0 "$server_pid"
vless="vless://$uuid@$srv:8443?security=reality&type=tcp&flow=xtls-rprx-vision&encryption=none&sni=$name&fp=chrome&pbk=$public&sid=$sid#lab"
ss="ss://$(printf %s "chacha20-ietf-poly1305:$password" | base64 -w0 | tr '+/' '-_' | tr -d =)@$srv:8388"

part 'ARMv7 REALITY + Vision handshake with the official server'
gzip -dc "$repo/qformifi/xray.gz" >"$tmp/arm"
chmod 700 "$tmp/arm"
cat >"$tmp/probe.json" <<JSON
{"server":"$srv","port":8443,"uuid":"$uuid","sni":"$name","publicKey":"$public","shortId":"$sid","fingerprint":"chrome","probe":true}
JSON
ip netns exec t9 qemu-arm -cpu cortex-a7 "$tmp/arm" -c "$tmp/probe.json" >"$tmp/arm.log" 2>&1 &
arm=$!
is 'emulated ARMv7 over REALITY' "$(ip netns exec t9 python3 xray-net.py tunnel)" 'TCP and UDP'
kill "$arm"
wait "$arm" || :
for protocol in tcp udp; do
    is "ARM tunnel $protocol exit" "$(grep "^$protocol " "$tmp/dns.log.v6" | cut -d' ' -f2 | sort -u)" "$srv6"
done
[[ $bad == 0 ]]
: >"$tmp/dns.log.v6"

install_local() { MIFI_MODEL=$profile MIFI_BOOT=manual on_t9 sh "$pack/install.sh" --local "$@"; }
install_link() { install_local --stdin <<<"$1"; }
# The shared soon() polls by assigning a command's output. With errexit a
# missing state file must be an empty result, not an interrupted poll.
mode6() {
    if [[ -r $run/ipv6.state ]]; then awk 'NR == 1 {print $1}' "$run/ipv6.state"; fi
}
# grep and pgrep return 1 (not an error) for an expected count of zero.
count() { "$@" || [[ $? == 1 ]]; }
check_engine() {
    is "installed $1 only" "$(find "$base" -name 'sslocal.gz' -o -name 'xray.gz')" "$base/$1.gz"
    is "only $1 running" "$(pgrep -af "^$run/(xray|sslocal) -c $run/config.json" | awk '{print $2}')" "$run/$1"
    soon 'automatic IPv6 enabled' proxy 25 mode6
}
check_client() {
    is 'A lookup' "$(dev dns api.spotify.com A)" 203.0.113.83
    is 'AAAA lookup' "$(dev dns api.spotify.com AAAA)" 2001:db8:3::83
    is 'proxied TCP' "$(dev tcp 203.0.113.83)" "$srv"
    is 'proxied UDP/443' "$(dev udp 203.0.113.83)" "$srv"
    is 'proxied IPv6 TCP' "$(dev tcp 2001:db8:3::83)" "$srv6"
    is 'proxied IPv6 UDP/443' "$(dev udp 2001:db8:3::83)" "$srv6"
    is 'direct TCP' "$(dev tcp 203.0.113.81)" "$t9"
    is 'direct IPv6 UDP' "$(dev udp 2001:db8:3::81)" "$t96"
}
test_t9() {
    is 'carrier DNS' "$(dev dns other.test A)" 203.0.113.81
    is 'proxy resolver never sees direct domains' "$(looked_up remote)" 'api.spotify.com.'
    is 'carrier resolver never sees proxied domains' "$(looked_up carrier)" 'other.test.'
    is 'inner TLS 1.3 through Vision' "$(ip netns exec dev curl -fsS --max-time 8 --noproxy '*' \
        --tlsv1.3 --cacert "$tmp/cert" --resolve "$name:443:203.0.113.83" "https://$name/")" "$srv"
    for protocol in tcp udp; do
        is "Xray auto $protocol checks both exits" "$(grep "^$protocol " "$tmp/dns.log.v6" | cut -d' ' -f2 | sort -u | paste -sd ' ')" "$t96 $srv6"
    done
    old=$(pid xray)
    ip netns exec srv ip6tables -A OUTPUT -p udp --dport 53 -j REJECT
    soon 'UDP outage blocks IPv6' block 25 mode6
    is 'blocked IPv6 cannot bypass Xray' "$(dev tcp 2001:db8:3::83)" 'failed ConnectionRefusedError'
    is 'IPv4 survives' "$(dev tcp 203.0.113.81)" "$t9"
    ip netns exec srv ip6tables -D OUTPUT -p udp --dport 53 -j REJECT
    soon 'UDP recovery restores IPv6' proxy 25 mode6
    is 'no restart across IPv6 mode changes' "$(pid xray)" "$old"

    part 'server outage never reroutes a learned proxy address or DNS query'
    ip netns exec t9 iptables -I OUTPUT -d "$srv" -p tcp --dport 8443 -j REJECT
    # Block the backend even for established connections.
    for proto in tcp udp; do
        result=$(dev "$proto" 203.0.113.83)
        case "$result" in
            failed*|nothing) is "no $proto fallback" blocked blocked ;;
            *) is "no $proto fallback" "$result" blocked ;;
        esac
    done
    dev dns open.spotify.com A >/dev/null
    is 'failed lookup never goes to carrier' "$(count grep -c '^carrier open.spotify.com[.]$' "$tmp/dns.log")" 0
    is 'unrelated direct traffic remains available' "$(dev tcp 203.0.113.81)" "$t9"
    ip netns exec t9 iptables -D OUTPUT -d "$srv" -p tcp --dport 8443 -j REJECT
    soon 'proxy recovers without direct fallback' "$srv" 20 dev tcp 203.0.113.83

    part 'VLESS upgrade preserves settings and lists'
    echo direct.test >>"$base/direct.txt"
    echo 203.0.113.82 >>"$base/proxy.txt"
    cp "$base"/{settings.conf,proxy.txt,direct.txt} "$tmp/"
    install_local --keep
    for f in settings.conf proxy.txt direct.txt; do
        cmp "$tmp/$f" "$base/$f"
    done
    check_engine xray
    is 'preserved proxy address' "$(dev tcp 203.0.113.82)" "$srv"
    set_to DEFAULT proxy
    q restart
    is 'direct suffix lookup' "$(dev dns www.direct.test A)" 203.0.113.80
    is 'direct suffix route' "$(dev tcp 203.0.113.80)" "$t9"
    is 'other traffic through Xray' "$(dev tcp 203.0.113.81)" "$srv"
    set_to DEFAULT direct

    part 'failed switch restores VLESS'
    mv "$pack/qformifi/sslocal.gz" "$tmp/good.gz"
    printf '#!/bin/sh\n[ "$1" = --version ] && exit 0\nexit 1\n' | gzip >"$pack/qformifi/sslocal.gz"
    if install_link "$ss"; then echo 'broken engine installed'; exit 1; fi
    mv "$tmp/good.gz" "$pack/qformifi/sslocal.gz"
    cmp "$tmp/settings.conf" "$base/settings.conf"
    is 'no unused client left in RAM' "$(find "$run" -name 'sslocal*')" ''
    check_engine xray
    check_client

    part 'switch to Shadowsocks and back'
    install_link "$ss"
    check_engine sslocal
    is 'old REALITY fields removed' "$(count grep -cE '^(PUBLIC_KEY|SHORT_ID|SNI|FINGERPRINT)=' "$base/settings.conf")" 0
    check_client
    install_link "$vless"
    check_engine xray
    check_client
}

for profile in t9 t10 a10 linkzone2 tmohs1 turbo2; do
    part "$profile fresh installation, automatic IPv6 and domain routing"
    if [[ $profile == t9 ]]; then
        MIFI_ENGINE=xray install_local --check
        [[ ! -e $base ]]
    fi
    install_link "$vless"
    is 'model' "$(cat "$base/model")" "$profile"
    q panel status >"$tmp/panel"
    is 'panel identifies Xray' "$(grep '^engine=' "$tmp/panel")" engine=xray
    is 'panel knows model' "$(grep '^model=' "$tmp/panel")" "model=$profile"
    is 'panel omits credentials' "$(count grep -Fc -e "$uuid" -e "$public" "$tmp/panel")" 0
    q status >"$tmp/status"
    is 'no credentials in status' "$(count grep -Fc -e "$uuid" -e "$public" "$tmp/status")" 0
    check_engine xray
    check_client
    if [[ $profile == t9 ]]; then test_t9; fi
    q stop
    q web status
    q web http
    grep -q '^http://' "$run/web.url"
    ip netns exec dev curl -kfSs --max-time 10 "$(cat "$run/web.url")" -o "$tmp/home"
    grep -q '<html data-hotspot' "$tmp/home"
    state >"$tmp/firewall"
    is 'firewall and policy rules removed' "$(count grep -cE 'MIFI_|233' "$tmp/firewall")" 0
    is 'no client remains' "$(count pgrep -fc "^$run/(xray|sslocal|probe6) ")" 0
    is 'no credential files remain in RAM' "$(find "$run" -name config.json -o -name probe6.json)" ''
    echo DELETE | q purge
    [[ ! -e $base ]]
done
if [[ $bad != 0 ]]; then echo "$bad Xray network tests FAILED"; exit 1; fi
echo 'Xray network tests passed'
