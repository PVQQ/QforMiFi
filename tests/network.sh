#!/bin/bash
# Runs QforMiFi between simulated clients, a hotspot, a server and the internet.
# It changes /data, /etc/init.d and root's password and shell, so run it only on
# a machine you can throw away, as root:  THROWAWAY=yes tests/network.sh
#
# Needs: busybox dnsmasq dropbear-bin openssh-client iproute2 iptables python3-dnslib curl git gcc
# SS is a folder with sslocal and ssserver for this machine. It is filled if missing.

[ "$THROWAWAY" = yes ] && [ "$(id -u)" = 0 ] || { sed -n '2,8s/^# \{0,1\}//p' "$0"; exit 2; }
exec > >(sed -u '/QforMiFi Web password/d')
cd "$(dirname "$0")" || exit 1
repo=$(cd .. && pwd) base=/data/qformifi run=/run/qformifi
tmp=$(mktemp -d) || exit 1
SS=${SS:-$tmp/ss}

if [ ! -x "$SS/sslocal" ]; then
    file=shadowsocks-v1.25.0.x86_64-unknown-linux-musl.tar.xz
    curl -fsSL -o "$tmp/$file" "https://github.com/shadowsocks/shadowsocks-rust/releases/download/v1.25.0/$file" || exit 1
    echo "8439bf43c324b0fc273e663d0b1f8926fd8f666cbd1e0fd59b35096f0e778e92  $tmp/$file" | sha256sum -c - || exit 1
    mkdir -p "$SS"; tar -xJf "$tmp/$file" -C "$SS" sslocal ssserver
fi

# Test the actual updater already installed on v1.4.2. Only the URL is
# redirected to the release mirror inside the throwaway network.
curl --retry 3 -fsSL -o "$tmp/previous.sh" "https://github.com/PVQQ/QforMiFi/releases/download/v1.4.2/install.sh" || exit 1
echo "a6afee84a2fe068ab3ba5b2633b7200facb475d4c95276c2732041fa0670c1b3  $tmp/previous.sh" | sha256sum -c - || exit 1

# ---------- the network ----------
#   dev (a phone) --- t9 (bridge0, rmnet0) --- net (carrier and web sites) --- srv (Shadowsocks)

# Model the hotspot's RAM filesystem after downloads. Never mount over
# the host's /run. Both CI suites start in a private mount namespace.
if [ "${HOTSPOT_RUN:-}" = yes ]; then
    [ /proc/self/ns/mnt -ef /proc/1/ns/mnt ] && exit 2
    [ "$(findmnt -n -o PROPAGATION -T /run)" = private ] || exit 2
    findmnt -T /run
    mount -t tmpfs -o nosuid,nodev,mode=755,size=128m hotspot-run /run || exit 1
fi

t9=10.64.0.2 t96=2001:db8:b::2 srv=198.51.100.10 srv6=2001:db8:c::10       # as seen by web sites
for n in dev t9 net srv; do ip netns add $n && ip -n $n link set lo up || exit 1; done
cable() { ip link add "$2" netns "$1" type veth peer name "$4" netns "$3"; ip -n "$1" link set "$2" up; ip -n "$3" link set "$4" up; }
address() { n=$1 dev=$2; shift 2; for a in "$@"; do case $a in *:*) ip -n "$n" addr add "$a" dev "$dev" nodad ;; *) ip -n "$n" addr add "$a" dev "$dev" ;; esac; done; }
gateway() { ip -n "$1" route add default via "$2"; ip -n "$1" -6 route add default via "$3"; }
cable dev eth0 t9 wlan0; cable t9 rmnet0 net t9; cable srv eth0 net srv
ip -n t9 link add bridge0 type bridge; ip -n t9 link set bridge0 up; ip -n t9 link set wlan0 master bridge0
address t9 bridge0 192.168.0.1/24 2001:db8:a::1/64; address dev eth0 192.168.0.50/24 2001:db8:a::50/64
address t9 rmnet0 $t9/24 $t96/64; address net t9 10.64.0.1/24 2001:db8:b::1/64
address net srv 198.51.100.1/24 2001:db8:c::1/64; address srv eth0 $srv/24 $srv6/64
address net lo 1.1.1.1/32 203.0.113.90/32 2606:4700:4700::1111/128
for i in 80 81 82 83; do address net lo 203.0.113.$i/32 2001:db8:3::$i/128; done
gateway dev 192.168.0.1 2001:db8:a::1; gateway t9 10.64.0.1 2001:db8:b::1; gateway srv 198.51.100.1 2001:db8:c::1
ip -n net -6 route add 2001:db8:a::/64 via 2001:db8:b::2
for n in t9 net; do ip netns exec $n sh -c 'echo 1 >/proc/sys/net/ipv4/ip_forward; echo 1 >/proc/sys/net/ipv6/conf/all/forwarding'; done
ip netns exec t9 iptables -t nat -A POSTROUTING -o rmnet0 -j MASQUERADE

password='p"a\$s w@:/%&|#'
ip netns exec net python3 net.py serve "$tmp/dns.log" &
ip netns exec srv "$SS/ssserver" -s '[::]:8388' -k "$password" -m chacha20-ietf-poly1305 -U >"$tmp/srv.log" 2>&1 &
ip netns exec t9 dnsmasq -k -C /dev/null --bind-interfaces --listen-address=192.168.0.1 --no-resolv --server=10.64.0.1 \
    --address=/mobile.hotspot/192.168.0.1 --address=/hotspot.webui/192.168.0.1 \
    --cache-size=0 --user=root -x "$tmp/dnsmasq.pid" &
trap 'on_t9 $base/qformifi stop >/dev/null 2>&1; kill $(jobs -p) 2>/dev/null' EXIT

# ---------- helpers ----------

bad=0
is() { if [ "$2" = "$3" ]; then echo "  ok      $1"; else echo "  FAILED  $1: got '$2', wanted '$3'"; bad=$((bad+1)); fi; }
part() { echo "== $*"; }
dev() { ip netns exec dev python3 net.py "$@"; }
# Run a command on the T9, where BusyBox is /bin/sh.
shell='busybox mount --bind /usr/bin/busybox "$(readlink -f /bin/sh)" && exec "$@"'
on_t9() { ip netns exec t9 unshare -m busybox ash -c "$shell" sh "$@"; }
q() { on_t9 $base/qformifi "$@"; }
pid() { cat "$run/$1.pid"; }
state() { on_t9 sh -c 'for t in iptables ip6tables; do for b in mangle nat filter; do $t -t $b -S; done; done 2>/dev/null; ip rule; ip -6 rule'; }
set_to() { sed -i "s|^$1=.*|$1='$2'|" $base/settings.conf; }
looked_up() { grep "^$1" "$tmp/dns.log" | sort -u | cut -d' ' -f2 | tr '\n' ' ' | sed 's/ $//'; }
starts_at_boot() { ls /etc/rc*.d/S*qformifi 2>/dev/null | wc -l; }
# Wait until a command prints the wanted text, for up to SECONDS.
soon() { for _ in $(seq "$3"); do got=$("${@:4}"); [ "$got" != "$2" ] || break; sleep 1; done; is "$1" "$got" "$2"; }

# Use native executables and a shorter interval for periodic rechecks.
mkdir -p /data "$tmp/web"; cp -R "$repo" "$tmp/pack"; pack=$tmp/pack; rm -rf "$pack/.git" "$pack/build"
gzip -9c "$SS/sslocal" >"$pack/qformifi/sslocal.gz"
gzip -9c "$repo/build/mifiweb" >"$pack/qformifi/mifiweb.gz" || exit 1
cc -std=c99 -O2 -Wall -Wextra -Werror "$repo/tools/probe6.c" -o "$tmp/probe6" || exit 1
gzip -9c "$tmp/probe6" >"$pack/qformifi/probe6.gz" || exit 1
sed -i 's/^auto_interval=60/auto_interval=5/' "$pack/qformifi/qformifi"
mount -t tmpfs -o size=8300k data /data || exit 1  # the T9 has 8.1 MB

# Run the shipped ARM executable in user-mode emulation. Forward TCP and
# UDP through the same isolated x86 server and compare the observed source.
# The full transparent-proxy tests below use the native executable.
if [ "${ARM_SMOKE:-}" = yes ]; then
    part 'bundled ARMv7 proxy on an emulated Cortex-A7'
    gzip -dc "$repo/qformifi/sslocal.gz" >"$tmp/arm-client" || exit 1
    chmod 700 "$tmp/arm-client"
    qemu-arm -cpu cortex-a7 "$tmp/arm-client" --version || exit 1
    for pair in tcp:80 udp:443; do
        protocol=${pair%:*}
        port=${pair#*:}
        ip netns exec t9 qemu-arm -cpu cortex-a7 "$tmp/arm-client" --protocol tunnel \
            -b "192.168.0.1:$port" -f "203.0.113.81:$port" -s "$srv:8388" \
            -k "$password" -m chacha20-ietf-poly1305 -U >"$tmp/arm.log" 2>&1 &
        arm_pid=$!
        sleep 2
        soon "ARM $protocol traffic exits through the server" "$srv" 3 dev "$protocol" 192.168.0.1
        kill "$arm_pid" 2>/dev/null
        wait "$arm_pid" 2>/dev/null
        if [ "$bad" != 0 ]; then cat "$tmp/arm.log"; exit 1; fi
    done
fi

# ---------- the main script ----------

# Simulate the installed Shadowsocks profile. Both client archives cannot
# coexist on the T9 partition, even temporarily.
mkdir $base || exit 1
for f in "$pack"/qformifi/*; do
    case ${f##*/} in xray.gz|LICENSE.Xray|LICENSES.xray.gz) continue ;; esac
    cp "$f" "$base/" || exit 1
done
sleep 1
is 'direct before we start' "$(dev tcp 203.0.113.81)" $t9
is 'needs a server' "$(q start 2>&1 | grep -c 'fill in SERVER')" 1
set_to SERVER $srv; sed -i "s|^PASSWORD=.*|PASSWORD='$(printf %s "$password" | sed 's/[\\&|]/\\&/g')'|" $base/settings.conf
echo px.direct.test >$base/proxy.txt; printf 'direct.test\n203.0.113.99\r\n' >>$base/direct.txt
set_to DEFAULT proxy
is 'version' "$(q version)" "$(sed -n 's/^version=//p' "$base/qformifi")"
on_t9 ip rule add fwmark 0x5 priority 95 table 233
q check >/dev/null; is 'refuse a reserved table' $? 1
q stop >/dev/null
is 'preserve the existing rule' "$(on_t9 ip rule | grep -c 'fwmark 0x5 lookup 233')" 1
on_t9 ip rule del table 233
on_t9 ip route add unreachable default table 233
q install >/dev/null; is 'refuse an occupied table with no rule' $? 1
is 'preserve the existing route' "$(on_t9 ip route show table 233 | grep -c unreachable)" 1
on_t9 ip route del unreachable default table 233

part 'automatic IPv6 with a dual-stack carrier and Shadowsocks server'
mode6() { awk 'NR == 1 {print $1}' "$run/ipv6.state" 2>/dev/null; }
q start || exit 1
soon 'both paths are usable' proxy 20 mode6
is 'status shows the detected mode' "$(q status | grep -Fc 'IPv6 auto -> proxy')" 1
for protocol in tcp udp; do
    exits=$(grep "^$protocol " "$tmp/dns.log.v6" | cut -d' ' -f2 | sort -u | paste -sd ' ')
    is "$protocol probes arrived from both exits" "$exits" "$t96 $srv6"
done
dev dns www.direct.test AAAA >/dev/null
for protocol in tcp udp; do
    is "automatic IPv6, proxied $protocol" "$(dev "$protocol" 2001:db8:3::81)" "$srv6"
    is "automatic IPv6, direct $protocol" "$(dev "$protocol" 2001:db8:3::80)" "$t96"
done
old=$(pid sslocal)
kill -STOP "$(pid main)"
on_t9 ip6tables -t mangle -D PREROUTING -i bridge0 -j MIFI_PROXY
is 'removed the IPv6 TPROXY hook' $? 0
is 'missing IPv6 TPROXY cannot leak TCP' "$(dev tcp 2001:db8:3::81)" 'failed ConnectionRefusedError'
is 'missing IPv6 TPROXY cannot leak UDP' "$(dev udp 2001:db8:3::81)" 'failed ConnectionRefusedError'
kill -CONT "$(pid main)"
soon 'IPv6 forwarding is repaired' "$srv6" 15 dev tcp 2001:db8:3::81

part 'automatic IPv6 tracks outages without restarting IPv4'
check_fallback() {
    soon "$1 triggers fallback" block 25 mode6
    is 'status shows fallback' "$(q status | grep -Fc 'IPv6 auto -> block')" 1
    is 'IPv4 still works' "$(dev tcp 203.0.113.81)" "$srv"
    is 'same proxy during fallback' "$(pid sslocal)" "$old"
}
check_recovery() {
    soon "$1 restores IPv6" proxy 25 mode6
    is 'proxied IPv6 after recovery' "$(dev tcp 2001:db8:3::81)" "$srv6"
    is 'same proxy after recovery' "$(pid sslocal)" "$old"
}
ip netns exec srv ip6tables -A OUTPUT -o eth0 -j REJECT || exit 1
check_fallback 'server losing IPv6'
is 'the direct path is still up' "$(ip netns exec t9 python3 net.py tcp 2001:db8:3::81)" "$t96"
is 'TCP cannot bypass the server' "$(dev tcp 2001:db8:3::81)" 'failed ConnectionRefusedError'
is 'UDP cannot bypass the server' "$(dev udp 2001:db8:3::81)" 'failed ConnectionRefusedError'
ip netns exec srv ip6tables -D OUTPUT -o eth0 -j REJECT || exit 1
check_recovery 'server recovery'
ip netns exec srv ip6tables -A OUTPUT -p udp --dport 53 -j REJECT || exit 1
check_fallback 'only UDP failing at the server'
ip netns exec srv ip6tables -D OUTPUT -p udp --dport 53 -j REJECT || exit 1
check_recovery 'server UDP recovery'
ip -n t9 -6 route del default via 2001:db8:b::1 || exit 1
check_fallback 'loss of the carrier IPv6 default route'
ip -n t9 -6 route add default via 2001:db8:b::1 || exit 1
check_recovery 'carrier recovery'

part 'stop in the middle of an automatic IPv6 probe'
ip netns exec srv ip6tables -A OUTPUT -p tcp --dport 53 -j DROP || exit 1
probe_running() { pgrep -f "^$run/sslocal -c $run/probe6.json" >/dev/null && echo yes; }
soon 'a temporary tunnel is active' yes 15 probe_running
q stop
ip netns exec srv ip6tables -D OUTPUT -p tcp --dport 53 -j DROP || exit 1
soon 'stop closes the temporary tunnel' '' 5 probe_running
is 'stop leaves no probe process' "$(pgrep -fc "^$run/probe6 ")" 0
is 'stop clears probe files' "$(find "$run" -name 'probe6.pid' -o -name 'probe6.json' -o -name 'ipv6.state')" ''
is 'stop clears automatic rules and routing' "$(state | grep -cE 'MIFI_|233')" 0

for mode in block proxy; do
    part "everything through the server, IPv6: $mode"
    set_to IPV6 $mode; q restart; : >"$tmp/dns.log"
    is 'DNS, other name' "$(dev dns other.test A)" 203.0.113.81
    is 'DNS, direct name' "$(dev dns www.direct.test A)" 203.0.113.80
    is 'DNS, proxied name below a direct one' "$(dev dns px.direct.test A)" 203.0.113.82
    is 'DNS, admin page' "$(dev dns mobile.hotspot A)" 192.168.0.1
    is 'DNS, AT&T admin page' "$(dev dns hotspot.webui A)" 192.168.0.1
    is 'DNS to another server is caught' "$(dev dns other.test A 8.8.8.8)" 203.0.113.81
    is 'DNS over IPv6 is refused' "$(dev dns other.test A 2001:db8:a::1)" 'failed ConnectionRefusedError'
    is 'the carrier saw only direct names' "$(looked_up carrier)" www.direct.test.
    is 'TCP' "$(dev tcp 203.0.113.81)" $srv
    is 'TCP, direct' "$(dev tcp 203.0.113.80)" $t9
    is 'TCP, proxied below direct' "$(dev tcp 203.0.113.82)" $srv
    is 'UDP' "$(dev udp 203.0.113.81)" $srv
    is 'UDP, direct' "$(dev udp 203.0.113.80)" $t9
    if [ $mode = block ]; then
        is 'TCP over IPv6' "$(dev tcp 2001:db8:3::81)" 'failed ConnectionRefusedError'
        is 'UDP over IPv6' "$(dev udp 2001:db8:3::81)" 'failed ConnectionRefusedError'
    else
        dev dns direct.test AAAA >/dev/null
        is 'TCP over IPv6' "$(dev tcp 2001:db8:3::81)" $srv6
        is 'UDP over IPv6' "$(dev udp 2001:db8:3::81)" $srv6
        is 'TCP over IPv6, direct' "$(dev tcp 2001:db8:3::80)" $t96
        is 'UDP over IPv6, direct' "$(dev udp 2001:db8:3::80)" $t96
    fi
done

part 'sslocal dies'
kill -STOP "$(pid main)"; kill -9 "$(pid sslocal)"; sleep 1
is 'nothing goes direct, TCP' "$(dev tcp 203.0.113.81 | cut -c1-6)" failed
is 'nothing goes direct, UDP' "$(dev udp 203.0.113.81 | cut -c1-6)" failed
is 'nothing goes direct, IPv6' "$(dev tcp 2001:db8:3::81 | cut -c1-6)" failed
kill -CONT "$(pid main)"; soon 'it comes back' $srv 15 dev tcp 203.0.113.81

part 'the firmware flushes the firewall'
on_t9 sh -c 'iptables -t mangle -F; iptables -t nat -F PREROUTING; ip6tables -F; ip rule del table 233'
soon 'TCP' $srv 15 dev tcp 203.0.113.81; soon 'TCP over IPv6' $srv6 5 dev tcp 2001:db8:3::81
is 'UDP' "$(dev udp 203.0.113.81)" $srv; is 'DNS' "$(dev dns other.test A)" 203.0.113.81

part 'single rules go missing'
cut_rule() { on_t9 sh -c 'n=$($0 -t $1 -S $2 | grep "^-A" | grep -n -m1 -e "$3" | cut -d: -f1); [ -n "$n" ] && $0 -t $1 -D $2 $n' "$@" || is "there is a rule '$4' to remove" no yes; }
rules() { state | grep -c '^-A MIFI_'; }
all=$(rules)
while read -r tool table chain text; do
    cut_rule $tool $table $chain "$text" </dev/null
    soon "$tool $chain $text" "$all" 12 rules </dev/null
done <<EOF
iptables mangle MIFI_PROXY -p tcp .*TPROXY
iptables mangle MIFI_PROXY 192.168.0.0/16
iptables nat MIFI_DNS -p tcp
ip6tables mangle MIFI_PROXY -p tcp .*TPROXY
ip6tables filter MIFI_V6DNS -p tcp
EOF

part 'rules are replaced by wrong ones, as many as before'
contents() { state | grep '^-A MIFI_'; }
good=$(contents)
while read -r change; do
    on_t9 sh -c "$change" </dev/null || is "$change" failed worked
    soon "$change" "$good" 12 contents </dev/null
done <<EOF
iptables -t nat -R MIFI_DNS 1 -p udp --dport 53 -j REDIRECT --to-ports 60053
iptables -t nat -R MIFI_DNS 1 -p tcp --dport 53 -j REDIRECT --to-ports 53
iptables -t mangle -D MIFI_PROXY 1; iptables -t mangle -A MIFI_PROXY -m addrtype --dst-type LOCAL -j RETURN
ip6tables -t mangle -R MIFI_PROXY 1 -p tcp -j RETURN
ip6tables -R MIFI_V6DNS 1 -p tcp --dport 53 -j ACCEPT
EOF
sleep 8; n=$(grep -c 'rules set' $run/log); sleep 11; is 'then leaves them alone' "$(grep -c 'rules set' $run/log)" "$n"
# The counters of a chain start again when it is emptied.
used() { on_t9 iptables -t mangle -L MIFI_PROXY 1 -v -x -n | awk '{print ($1 > 0) ? "kept" : "emptied"}'; }
dev udp 192.168.0.1 >/dev/null; is 'traffic is counted' "$(used)" kept
on_t9 iptables -t nat -D MIFI_DNS 1; soon 'a broken chain is repaired' "$good" 12 contents; is 'and the good ones are not touched' "$(used)" kept
is 'TCP' "$(dev tcp 203.0.113.81)" $srv; is 'TCP over IPv6' "$(dev tcp 2001:db8:3::81)" $srv6

part 'the policy routing is wrong'
routing() { on_t9 sh -c 'ip rule | grep 233; ip -6 rule | grep 233; ip route show table 233; grep "^0* 00 .* lo$" /proc/net/ipv6_route | awk "{print \"IPv6\", \$9}"' | sed 's/ *$//'; }
good=$(routing)
while read -r change; do
    on_t9 sh -c "$change" </dev/null || is "$change" failed worked
    soon "$change" "$good" 12 routing </dev/null
done <<EOF
ip rule del table 233; ip rule add fwmark 0x5 priority 100 table 233
ip rule del table 233; ip rule add fwmark 0x1000000 priority 40000 table 233
ip rule del table 233; ip rule add from 192.168.0.50 fwmark 0x1000000 priority 100 table 233
ip rule add fwmark 0x5 priority 90 table 233
ip route del local default dev lo table 233
ip route del local default dev lo table 233; ip route add unreachable default table 233
ip -6 rule del table 233; ip -6 rule add fwmark 0x5 priority 100 table 233
ip -6 rule add fwmark 0x5 priority 90 table 233
ip -6 route del local ::/0 dev lo table 233
ip -6 route del local ::/0 dev lo table 233; ip -6 route add unreachable ::/0 dev lo table 233
EOF
is 'TCP' "$(dev tcp 203.0.113.81)" $srv; is 'TCP over IPv6' "$(dev tcp 2001:db8:3::81)" $srv6

part 'IPv6 from proxy to block, and back'
ours6() { on_t9 sh -c 'ip6tables -t mangle -S; ip6tables -S; ip -6 rule | sed "s/.*233.*/rule 233/"; grep -E "^0{32} 00 .* [89a-f][0-9a-f]{7} +lo$" /proc/net/ipv6_route | sed "s/.*/route 233/"' | grep -E 'MIFI_|233' | sort; }
proxy6=$(ours6)
set_to IPV6 block; q restart; block6=$(ours6)
is 'no proxy rules, no route' "$(echo "$block6" | grep -cE 'MIFI_PROXY|FORWARD.*MIFI_V6DNS|233')" 0
is 'TCP over IPv6' "$(dev tcp 2001:db8:3::81)" 'failed ConnectionRefusedError'
on_t9 sh -c 'ip6tables -t mangle -N MIFI_PROXY; ip6tables -t mangle -A PREROUTING -i bridge0 -j MIFI_PROXY; ip6tables -A FORWARD -i bridge0 -j MIFI_V6DNS; ip -6 rule add fwmark 0x1000000 priority 100 table 233'
soon 'old rules are noticed and removed' "$block6" 12 ours6
set_to IPV6 proxy; q restart
is 'same rules as before' "$(ours6)" "$proxy6"
on_t9 sh -c 'ip6tables -N MIFI_NOV6; ip6tables -A MIFI_NOV6 -j REJECT; ip6tables -A FORWARD -i bridge0 -j MIFI_NOV6'
soon 'old rules are noticed and removed' "$proxy6" 12 ours6
is 'TCP over IPv6' "$(dev tcp 2001:db8:3::81)" $srv6

part 'everything direct except Spotify'
set_to DEFAULT direct; cat "$pack/qformifi/proxy.txt" >>$base/proxy.txt; q restart; : >"$tmp/dns.log"
is 'DNS, Spotify' "$(dev dns api.spotify.com A)" 203.0.113.83; dev dns open.spotify.com AAAA >/dev/null; dev dns notspotify.com A >/dev/null
is 'DNS, other name' "$(dev dns other.test A)" 203.0.113.81
is 'DNS, admin page' "$(dev dns mobile.hotspot A)" 192.168.0.1
is 'the server saw' "$(looked_up remote)" 'api.spotify.com. open.spotify.com.'
is 'the carrier saw' "$(looked_up carrier)" 'notspotify.com. other.test.'
is 'Spotify, TCP' "$(dev tcp 203.0.113.83)" $srv; is 'Spotify, UDP' "$(dev udp 203.0.113.83)" $srv; is 'Spotify, IPv6' "$(dev tcp 2001:db8:3::83)" $srv6
is 'other, TCP' "$(dev tcp 203.0.113.81)" $t9; is 'other, UDP' "$(dev udp 203.0.113.81)" $t9
kill -9 "$(pid sslocal)"; sleep 9
is 'DNS after a crash' "$(dev dns api.spotify.com A)" 203.0.113.83; is 'Spotify after a crash' "$(dev tcp 203.0.113.83)" $srv

part 'other cases'
set_to DEFAULT proxy; set_to SERVER $srv6; q restart; is 'server over IPv6' "$(dev tcp 203.0.113.81)" $srv
echo 'bad entry!' >>$base/direct.txt; is 'a typo in a list is reported' "$(q restart 2>&1 | grep -c "'bad entry!' is not")" 1
is 'and the proxy keeps running' "$(dev tcp 203.0.113.81)" $srv; sed -i '$d' $base/direct.txt
q status
sleep 300 & other=$!; main=$(pid main); echo $other >$run/main.pid
is "another program's number is not ours" "$(q status | head -n 1)" 'service:  stopped'
q stop; is 'and it is not stopped' "$(kill -0 $other && echo alive)" alive; kill $other; kill "$main" 2>/dev/null
part 'stop'
q stop; q stop; sleep 1
is 'TCP' "$(dev tcp 203.0.113.81)" $t9; is 'DNS' "$(dev dns other.test A)" 203.0.113.81; is 'TCP over IPv6' "$(dev tcp 2001:db8:3::81)" 2001:db8:a::50
is 'no rules left' "$(state | grep -cE 'MIFI_|233')" 0
is 'no programs left' "$(pgrep -f "$run|qformifi main" | wc -l)" 0

# ---------- install, start at boot, uninstall ----------

part 'install that fails'
set_to SERVER $srv; cp $base/sslocal.gz "$tmp/good.gz"
printf '#!/bin/busybox ash\n[ "$1" = --version ] && exit 0\necho broken >&2; exit 1\n' | gzip >$base/sslocal.gz
q install >/dev/null 2>&1; is 'reports it' $? 1
is 'goes direct' "$(dev tcp 203.0.113.81)" $t9; is 'no rules left' "$(state | grep -cE 'MIFI_|233')" 0; is 'does not start at boot' "$(starts_at_boot)" 0
part 'install'
cp "$tmp/good.gz" $base/sslocal.gz; q install; is 'works' "$?$(dev tcp 203.0.113.81)" 0$srv; is 'starts at boot' "$(starts_at_boot)" 4
q install >/dev/null; is 'works twice' "$?$(dev tcp 203.0.113.81)" 0$srv
part 'commands at the same time'
q stop; q start >/dev/null & a=$!; q start >/dev/null & wait $a $!
mains() { n=0; for p in $(pgrep -f 'qformifi main'); do pgrep -f 'qformifi main' | grep -qx "$(awk '{print $4}' "/proc/$p/stat" 2>/dev/null)" || n=$((n+1)); done; echo $n; }
soon 'one copy runs' 1 25 mains
part 'nothing goes direct during a restart'
(while :; do dev tcp 203.0.113.81; sleep 0.2; done) >"$tmp/seen" & loop=$!
q restart; kill $loop; is 'never' "$(grep -c "$t9" "$tmp/seen")" 0
part 'the firmware puts its own rules first'
on_t9 sh -c 'iptables -t mangle -I PREROUTING -p tcp -j ACCEPT; iptables -t nat -I PREROUTING -p udp -j ACCEPT; ip6tables -t mangle -I PREROUTING -p tcp -j ACCEPT'
soon 'TCP' $srv 12 dev tcp 203.0.113.81; soon 'TCP over IPv6' $srv6 5 dev tcp 2001:db8:3::81; is 'DNS' "$(dev dns other.test A)" 203.0.113.81
is 'one copy of the rule' "$(state | grep -c 'PREROUTING.*MIFI_DNS')" 1
sleep 8; n=$(grep -c 'rules set' $run/log); sleep 11; is 'then leaves it alone' "$(grep -c 'rules set' $run/log)" "$n"
part 'the main loop is killed'
old=$(pid sslocal); kill -9 "$(pid main)"; q start; is 'the old sslocal is gone' "$(kill -0 "$old" 2>/dev/null || echo gone)" gone; is 'TCP' "$(dev tcp 203.0.113.81)" $srv
part 'reboot'
pkill -9 -f 'qformifi main'; pkill -9 sslocal; pkill -9 -f dnsmasq.conf
on_t9 sh -c 'iptables -t mangle -F; iptables -t nat -F PREROUTING; iptables -t mangle -X; iptables -t nat -X; ip6tables -F; ip6tables -X; ip6tables -t mangle -F; ip6tables -t mangle -X
    ip rule del table 233; ip -6 rule del table 233; ip route flush table 233; ip -6 route flush table 233; ip link set bridge0 down; ip addr flush dev bridge0'
mv $run "$tmp/before-reboot"
SECONDS=0; on_t9 /etc/init.d/qformifi start; is 'does not hold up the startup' "$([ $SECONDS -le 2 ] && echo yes)" yes
sleep 3; ip -n t9 link set bridge0 up; address t9 bridge0 192.168.0.1/24 2001:db8:a::1/64
soon 'TCP' $srv 20 dev tcp 203.0.113.81; is 'DNS' "$(dev dns other.test A)" 203.0.113.81
part 'uninstall'
q uninstall; is 'TCP' "$(dev tcp 203.0.113.81)" $t9; is 'no rules left' "$(state | grep -cE 'MIFI_|233')" 0
is 'does not start at boot' "$(ls /etc/init.d/qformifi /etc/rc*.d/*qformifi 2>/dev/null | wc -l)" 0
rm -rf $base

# ---------- the one-step installer ----------

# Both SSH and local installs see the same synthetic board in their own mount
# namespaces. Keep the inode when changing models so the bind mount follows it.
test_board() { printf 'Hardware : %s\n' "$1" >"$tmp/cpuinfo"; }
test_board R717
printf '#!/usr/bin/busybox ash\nexec busybox ash "$@"\n' >/opt/mifish; chmod +x /opt/mifish; echo /opt/mifish >>/etc/shells
usermod -s /opt/mifish root; echo root:ci-guest-123 | chpasswd
dropbearkey -t rsa -f "$tmp/host_key" >/dev/null 2>&1
on_t9 sh -c 'busybox mount --bind "$1" /proc/cpuinfo || exit 1; shift; exec "$@"' sh "$tmp/cpuinfo" \
    "${DROPBEAR:-dropbear}" -F -E -r "$tmp/host_key" -p 192.168.0.1:22 2>"$tmp/ssh.log" &

# The package as GitHub packs it, and the installer that downloads it from here
pack_web() {
    (cd "$pack" && tar -czf "$tmp/web/QforMiFi.tar.gz" --transform 's|^\.|QforMiFi|' .)
    (cd "$tmp/web" && sha256sum QforMiFi.tar.gz >SHA256SUMS)
}
pack_web; sed 's|^url=.*|url=http://203.0.113.90:8000|' "$pack/install.sh" >"$tmp/web/install.sh"
(cd "$tmp/web" && exec ip netns exec net python3 -m http.server 8000 >/dev/null 2>&1) &
link="ss://$(printf %s "chacha20-ietf-poly1305:$password" | base64 -w0 | tr '+/' '-_' | tr -d =)@$srv:8388#my%20node"
from_computer() { ip netns exec dev python3 net.py answer "$1" "${2:-ci-guest-123}" sh "$pack/install.sh" "${@:3}"; }
# On the T9 itself, with the download and without a terminal
from_t9() { ip netns exec t9 setsid unshare -m busybox ash -c "busybox mount --bind $tmp/cpuinfo /proc/cpuinfo && $shell" sh sh -c 'wget -qO- http://203.0.113.90:8000/install.sh | sh -s -- "$@"' sh "$@" </dev/null; }
spotify() { dev dns api.spotify.com A >/dev/null; dev tcp 203.0.113.83; }     # a new lookup, as after a restart
works() { is 'Spotify' "$(dev dns api.spotify.com A) $(dev tcp 203.0.113.83)" "203.0.113.83 $srv"; is 'the rest' "$(dev tcp 203.0.113.81)" $t9; }
auto_installed() {
    is "$1 defaults to IPv6 auto" "$(grep -Fxc "IPV6='auto'" "$base/settings.conf")" 1
    soon "$1 detects working IPv6" proxy 20 mode6
    is "$1 proxied AAAA lookup" "$(dev dns api.spotify.com AAAA)" 2001:db8:3::83
    is "$1 proxied IPv6 TCP" "$(dev tcp 2001:db8:3::83)" "$srv6"
    is "$1 proxied IPv6 UDP" "$(dev udp 2001:db8:3::83)" "$srv6"
    is "$1 direct IPv6" "$(dev tcp 2001:db8:3::81)" "$t96"
}
leftovers() { is 'no files left' "$(ls -d /run/qformifi.* /tmp/qformifi.* $base/.stage.* /run/mifi.* 2>/dev/null | wc -l)" 0; }
same() { is 'nothing in /data changed' "$(diff -r "$tmp/kept" $base && echo same)" same; }
sleep 1

part 'install that cannot work'
echo invalid >"$tmp/web/SHA256SUMS"
from_t9 "$link" 2>&1 | grep -q 'SHA256 verification failed'; is 'reject a bad checksum' $? 0
pack_web
from_computer vmess://x >/dev/null; is 'wrong link' $? 1
from_computer "$link" nope >/dev/null; is 'wrong password' $? 1
from_computer '' | tail -n 3; is 'no link' "${PIPESTATUS[0]}" 1
test_board 'Qualcomm Technologies, Inc MDM9207'
from_t9 --local "$link" >/dev/null 2>&1; is 'a chipset alone is not a model' $? 1
test_board RT410
from_t9 --local "$link" >/dev/null 2>&1; is 'RT410 needs a carrier profile' $? 1
test_board R717
MIFI_HOST=192.168.0.1 MIFI_MODEL=t10 from_computer "$link" >/dev/null; is 'reject a conflicting model over SSH' $? 1
MIFI_LAN=rmnet0 from_t9 "$link" >/dev/null 2>&1; is 'never select the cellular uplink as LAN' $? 1
ip -n t9 link add br-lan type bridge && ip -n t9 link set br-lan up &&
    address t9 br-lan 192.168.8.1/24 || exit 1
from_t9 --local --check >/dev/null 2>&1; is 'ambiguous LAN without SSH' $? 1
before=$(state)
from_computer '' ci-guest-123 --check >"$tmp/report"; is 'SSH preflight without a server link' $? 0
is 'reports the preflight result' "$(grep -c 'preflight passed' "$tmp/report")" 1
is 'preflight leaves firewall and routing alone' "$(state)" "$before"
ip -n t9 link del br-lan || exit 1
is 'nothing on the T9' "$(ls -A /data | wc -l)" 0; leftovers
part 'fresh install with insufficient storage'
head -c 4194304 /dev/zero >/data/filler
from_t9 "$link" >"$tmp/report" 2>&1; is 'reports low capacity' "$(grep -c '5 MiB' "$tmp/report")" 1
is 'no new directory or password on disk' "$(test ! -e "$base" && echo yes)" yes
rm /data/filler
part 'install from a computer, with the command in the README'
ip netns exec dev python3 net.py answer "$link" ci-guest-123 bash -c 'curl -fsSL http://203.0.113.90:8000/install.sh | sh' >"$tmp/installation"; is 'reports success' $? 0
works; leftovers; is 'starts at boot' "$(starts_at_boot)" 4
is 'identified T9 over SSH' "$(cat "$base/model")" t9
auto_installed t9
is 'password' "$(sed -n "s/^PASSWORD='\(.*\)'$/\1/p" $base/settings.conf)" "$password"
old=$(pid main)
from_t9 --local --check >"$tmp/report"; is 'preflight on a running hotspot' $? 0
is 'no proxy secret in report' "$(grep -Fc -e "$password" -e "$link" "$tmp/report")" 0
is 'preflight leaves the service running' "$(pid main)" "$old"
part 'standalone hotspot HTTPS, password and offline node switch'
TEST_NODE="$link" ip netns exec dev python3 phone.py "$tmp/installation"
is 'phone login, encrypted backup, stop, restore and resume' $? 0
on_t9 sh -c 'busybox mount --bind "$1" /proc/cpuinfo && exec /data/qformifi/qformifi web http' sh "$tmp/cpuinfo" >"$tmp/http"
is 'T9 explicit HTTP mode' "$(grep -c '^QforMiFi Web: http://192.168.0.1:' "$tmp/http")" 1
is 'T9 self-contained HTTP dashboard' "$(ip netns exec dev curl -fsS --max-time 10 "$(cat "$run/web.url")" | grep -c '<html data-hotspot')" 1
part 'authenticated HTTP update from v1.4.2, manager reload and sign-in'
(cd "$tmp/web" && cp QforMiFi.tar.gz QforMiFi-ss.tar.gz && sha256sum QforMiFi-ss.tar.gz >SHA256SUMS)
sed 's|https://github.com/PVQQ/QforMiFi/releases/latest/download|http://203.0.113.90:8000|' "$tmp/previous.sh" >"$base/update.sh"
sed -i 's/^version=.*/version=v1.4.2/' "$base/qformifi"
echo previous >"$run/web.sum"
TEST_NODE="$link" ip netns exec dev python3 http-update.py "$run" "$(sh "$pack/qformifi/qformifi" version)"
is 'HTTP Update keeps the address, password, nodes and rules' $? 0
is 'installs the new updater' "$(cmp -s "$pack/install.sh" "$base/update.sh" && echo yes)" yes
rm "$tmp/web/QforMiFi-ss.tar.gz"
(cd "$tmp/web" && sha256sum QforMiFi.tar.gz >SHA256SUMS)
q web https >"$tmp/secure"
is 'T9 returns to HTTPS' "$(grep -c '^QforMiFi Web: https://192.168.0.1:' "$tmp/secure")" 1
q web off
is 'Web can be disabled independently' "$(test ! -e "$run/web.pid" && echo yes)" yes
works
part 'computer-side manager with an authenticated SSH connection'
TEST_NODE="$link" ip netns exec dev python3 net.py answer '' ci-guest-123 python3 "$pack/tests/ssh-manager.py"
is 'status, invalid edits, save, conflict, stop and switch' $? 0
works; leftovers
part 'update'
set_to IPV6 block
echo keep >"$base/notes.new"
test_board 'Qualcomm Technologies, Inc MDM9207'
: >$base/direct.txt
set_to DNS 1.1.1.1; echo 203.0.113.82 >>$base/proxy.txt; echo '# my note' >>$base/settings.conf; cp $base/settings.conf $base/proxy.txt "$tmp/"
gzip -1c "$SS/sslocal" >"$pack/qformifi/sslocal.gz"; pack_web; old=$(pid sslocal)
from_computer '' >/dev/null; is 'reports success' $? 0
test_board R717
is 'preserves unrelated user files' "$(cat "$base/notes.new")" keep
rm -f "$base/notes.new"
is 'keeps the model and boot setting' "$(cat "$base/model") $(starts_at_boot)" 't9 4'
is 'update keeps the old block setting' "$(dev tcp 2001:db8:3::81)" 'failed ConnectionRefusedError'
is 'version matches the package' "$(sh "$pack/qformifi/qformifi" version)" "$(q version)"
is 'keeps an empty list' "$(wc -c <$base/direct.txt)" 0
is 'keeps the settings and lists' "$(cmp $base/settings.conf "$tmp/settings.conf" && cmp $base/proxy.txt "$tmp/proxy.txt" && echo same)" same
is 'has the new program' "$(cmp $base/sslocal.gz "$pack/qformifi/sslocal.gz" && [ "$old" != "$(pid sslocal)" ] && echo yes)" yes; works; leftovers
cp -R $base "$tmp/kept"

part 'update cut off half way'
sed '/^main "\$@"/d' "$pack/install.sh" >"$tmp/functions"; . "$tmp/functions"; setup >"$pack/setup"
printf '\n\n\ninstall\n' >"$pack/qformifi/request"
(cd "$pack" && tar -cf - qformifi setup) >"$tmp/full.tar"
rm -f "$pack/qformifi/request" "$pack/setup"
for size in 3000000 $(($(tar -tvf "$tmp/full.tar" | awk '{n += 512 + int(($3 + 511) / 512) * 512} /sslocal.gz/ {exit} END {print n}')))  $(($(wc -c <"$tmp/full.tar") - 12288)); do
    head -c "$size" "$tmp/full.tar" | on_t9 sh -c "$unpack" >/dev/null 2>&1; is "after $size bytes" "$([ $? != 0 ] && echo failed)" failed
done
same; works; leftovers

part 'updates that fail put the previous version back'
printf '#!/bin/busybox ash\n[ "$1" = --version ] && exit 0\necho broken >&2; exit 1\n' | gzip >"$pack/qformifi/sslocal.gz"; pack_web
from_computer ''; is 'new version does not start' $? 1
same; works; leftovers; is 'starts at boot' "$(starts_at_boot)" 4
echo 'not an ARM program' | gzip >"$pack/qformifi/sslocal.gz"; pack_web; old=$(pid sslocal)
from_t9 "$link"; is 'new version does not run on this T9' $? 1
same; is 'the old one was never stopped' "$(pid sslocal)" "$old"
kill -9 "$old"; soon 'and can still restart after a crash' $srv 15 spotify; works; leftovers; old=$(pid sslocal)
cp "$tmp/kept/sslocal.gz" "$pack/qformifi/"; pack_web; echo 'bad entry!' >>$base/proxy.txt; cp $base/proxy.txt "$tmp/kept/"
from_t9 "$link"; is 'list with a typo' $? 1
same; is 'the old one was never stopped' "$(pid sslocal)" "$old"; leftovers; sed -i '$d' $base/proxy.txt "$tmp/kept/proxy.txt"
{ cat "$SS/sslocal"; head -c 900000 /dev/urandom; } | gzip -9 >"$pack/qformifi/sslocal.gz"; pack_web
head -c $((8300 * 1024 - $(du -sb $base | cut -f1) - 400000)) /dev/zero >/data/other
old=$(pid main); from_t9; is '/data is full' $? 1
is 'the old one was never stopped' "$(pid main)" "$old"
kill -9 "$(pid sslocal)"; soon 'and can still restart after a crash' $srv 15 spotify; is 'with its own program' "$(gzip -dc $base/sslocal.gz | cmp - $run/sslocal && echo yes)" yes; same; works; leftovers; is 'starts at boot' "$(starts_at_boot)" 4; rm /data/other

printf '#!/bin/busybox ash\n[ "$1" = --version ] && exit 0\nexit 1\n' | gzip >"$pack/qformifi/sslocal.gz"; pack_web
mkdir $base/backup "$tmp/kept/backup"; q uninstall >/dev/null; q start >/dev/null
from_t9 >/dev/null 2>&1; is 'running but not set to start at boot, with a subfolder' $? 1
same; works; is 'still not set to start at boot' "$(ls /etc/init.d/qformifi /etc/rc*.d/*qformifi 2>/dev/null | wc -l)" 0; rmdir $base/backup "$tmp/kept/backup"
q stop >/dev/null; from_t9 >/dev/null 2>&1; is 'neither running nor set to start at boot' $? 1
stopped() { is 'still stopped' "$(q status | head -n 1) $(dev tcp 203.0.113.83)" "service:  stopped $t9"; is 'no rules left' "$(state | grep -cE 'MIFI_|233')" 0; }
same; stopped; is 'still not set to start at boot' "$(ls /etc/init.d/qformifi /etc/rc*.d/*qformifi 2>/dev/null | wc -l)" 0
q install >/dev/null; q stop >/dev/null; from_t9 >/dev/null 2>&1; is 'set to start at boot but stopped' $? 1
same; stopped; is 'still starts at boot' "$(starts_at_boot) $(stat -c %a /etc/init.d/qformifi)" '4 755'
interrupt() { p=$(pgrep -o -f 'qformifi[.][A-Za-z0-9]*/setup') && kill -HUP -- "-$(ps -o pgid= -p "$p" | tr -d ' ')"; }
cp "$tmp/good.gz" "$pack/qformifi/sslocal.gz"; pack_web
from_t9 "${link/$srv/[$srv6]}" >/dev/null 2>&1 & for _ in $(seq 9999); do pgrep -f 'qformifi main' >/dev/null && break; done; interrupt; is 'stopped, and interrupted as the new version starts' $? 0
soon 'the installer ends' 0 60 pgrep -c -f 'qformifi[.][A-Za-z0-9]*/setup'
same; stopped; is 'no programs left' "$(pgrep -f "$run/|qformifi main" | wc -l)" 0
printf '#!/bin/busybox ash\n[ "$1" = --version ] && exit 0\nexit 1\n' | gzip >"$pack/qformifi/sslocal.gz"; pack_web
q start >/dev/null; from_t9 >/dev/null 2>&1 &
replaced() { cmp -s $base/sslocal.gz "$pack/qformifi/sslocal.gz" && echo yes; }; soon 'the files are replaced' yes 60 replaced
sleep 3; interrupt; sleep 4; interrupt; is 'interrupted twice' $? 0
soon 'the installer ends' 0 60 pgrep -c -f 'qformifi[.][A-Za-z0-9]*/setup'
same; works; leftovers; is 'starts at boot' "$(starts_at_boot)" 4

part 'update that works but cannot start at boot'
cp "$tmp/good.gz" "$pack/qformifi/sslocal.gz"; pack_web
mount --bind /usr/bin/false /usr/sbin/update-rc.d; from_t9 "${link/$srv/[$srv6]}"; is 'reports startup registration failure' $? 3; umount /usr/sbin/update-rc.d
is 'keeps the new settings' "$(sed -n "s/^SERVER=//p" $base/settings.conf)" "'$srv6'"; works; leftovers
from_t9 "$link" >/dev/null; is 'fixed by the next one' "$?$(starts_at_boot)" 04

part 'install on the T9 itself, over damaged settings'
cp "$tmp/good.gz" "$pack/qformifi/sslocal.gz"; pack_web
sed -i '/^METHOD=/d' $base/settings.conf; from_t9 "$link"; is 'a setting is missing' "$?$(grep -c '^METHOD=' $base/settings.conf)" 01; works
: >$base/settings.conf; from_t9 "$link"; is 'settings are empty' "$?$(grep -c '^[A-Z0-9]*=' $base/settings.conf)" 08; works; leftovers

part 'on-device update and purge'
sed -i 's|https://github.com/PVQQ/QforMiFi/releases/latest/download|http://203.0.113.90:8000|' "$base/update.sh"
on_t9 sh -c 'busybox mount --bind "$1" /proc/cpuinfo; /data/qformifi/qformifi update' sh "$tmp/cpuinfo"
is 'update from the stable release' $? 0
works
echo cancel | q purge >/dev/null; is 'purge requires confirmation' $? 1
is 'still installed' "$(starts_at_boot)" 4
mkdir -p "$run/snapshot.X1y2Z3"/{old,new}
: >"$run/settings.999999"
: >"$run/settings.999999.mine"
: >"$run/settings.999999.mine.42"
echo DELETE | q purge >/dev/null; is 'purge confirmed' $? 0
is 'purge removes private recovery copies' "$(test ! -d "$run/snapshot.X1y2Z3" && echo yes)" yes
is 'purge removes temporary settings only' "$(test ! -e "$run/settings.999999" && test -f "$run/settings.999999.mine" && test -f "$run/settings.999999.mine.42" && echo yes)" yes
rm "$run/settings.999999.mine" "$run/settings.999999.mine.42"
is 'settings removed' "$(test ! -e "$base" && echo yes)" yes
is 'boot links removed' "$(starts_at_boot)" 0
is 'direct after purge' "$(dev tcp 203.0.113.81)" "$t9"

part 'additional hotspot profiles'
# Exercise alternate bridge names with real traffic, on the original subnet
# so the same client, modem, DNS and SSH sessions can be reused.
rename_bridge() {
    ip -n t9 link set "$1" down && ip -n t9 addr flush dev "$1" &&
        ip -n t9 link set "$1" name "$2" && ip -n t9 link set "$2" up &&
        address t9 "$2" 192.168.0.1/24 2001:db8:a::1/64 || exit 1
}
rename_bridge bridge0 br0
for profile in t10 a10 linkzone2 tmohs1 turbo2; do
    part "$profile on br0"
    case "$profile" in
        t10|a10)
            test_board RT410
            MIFI_HOST=192.168.0.1 MIFI_MODEL=$profile MIFI_BOOT=manual from_computer "$link" ;;
        linkzone2)
            test_board MW43TM
            MIFI_BOOT=manual from_t9 --local "$link" ;;
        tmohs1)
            test_board TMOHS1
            MIFI_LAN=br0 MIFI_BOOT=manual from_t9 "$link" ;;
        turbo2)
            test_board CT2MHS01
            MIFI_BOOT=manual from_t9 "$link" ;;
    esac
    is "$profile installed" $? 0
    is 'saved the model' "$(cat "$base/model")" "$profile"
    is "$profile Web manager over Wi-Fi" "$(ip netns exec dev curl -kfSs --max-time 10 "$(cat "$run/web.url")" | grep -c '<html data-hotspot')" 1
    is 'selected the client bridge' "$(cat "$run/lan")" br0
    is 'manual startup' "$(cat "$base/boot") $(starts_at_boot)" 'manual 0'
    works
    is 'proxied UDP' "$(dev udp 203.0.113.83)" "$srv"
    auto_installed "$profile"
    if [ "$profile" = t10 ]; then
        old=$(pid main)
        test_board CT2MHS01
        from_t9 --local --keep >/dev/null 2>&1; is 'reject a changed model on update' $? 1
        is 'model mismatch leaves the original process running' "$(pid main)" "$old"
        test_board 'Qualcomm Technologies, Inc MDM9207'
        set_to IPV6 proxy
        from_t9 --local --keep; is 'update without a board ID' $? 0
        is 'update keeps the old proxy setting' "$(grep -Fxc "IPV6='proxy'" "$base/settings.conf")" 1
        is 'kept the model, bridge and boot preference' \
            "$(cat "$base/model") $(cat "$run/lan") $(cat "$base/boot") $(starts_at_boot)" 't10 br0 manual 0'
        works
    fi
    echo DELETE | on_t9 "$base/qformifi" purge >/dev/null; is "$profile purged" $? 0
    is 'no rules left' "$(state | grep -cE 'MIFI_|233')" 0
    is 'back to direct' "$(dev tcp 203.0.113.83)" "$t9"
    leftovers
done
rename_bridge br0 bridge0

echo; if [ $bad = 0 ]; then echo 'network tests passed'; else echo "$bad network tests FAILED"; exit 1; fi
