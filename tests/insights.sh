#!/bin/sh
# All files, clock, DNS and TCP probes are synthetic. No traffic or root.
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "${tmp:?}"' EXIT
fs=$tmp/fs base=$tmp/base run=$tmp/run
export MIFI_BASE=$base MIFI_RUN=$run MIFI_FS=$fs
bat=$fs/sys/class/power_supply/battery
net=$fs/proc/net
modem=$fs/sys/class/net/rmnet_data0/device
mkdir -p "$base" "$run" "$bat" "$net" "$modem" "$fs/tmp" "$fs/bin" "$fs/run"

SH=${SH:-sh}
# shellcheck disable=SC2086
insights() { $SH qformifi/insights.sh "$@"; }
expect() { if ! printf '%s\n' "$1" | grep -Fxq "$2"; then echo "Expected $2 in:"; echo "$1"; exit 1; fi; }
private() { if printf '%s\n' "$1" | grep -Eiq 'private|sensitive|[a-z]+://'; then echo "unexpected private data"; exit 1; fi; }
reading() {
    echo "$1.25 0.00" >"$fs/proc/uptime"
    {
        echo " wlan0: 1000000 0 0 0 0 0 0 0 5000000 0 0 0 0 0 0 0"
        echo " rmnet_data0: $2 0 0 0 0 0 0 0 $3 0 0 0 0 0 0 0"
        echo " rmnet0: 555 0 0 0 0 0 0 0 999 0 0 0 0 0 0 0"
    } >"$net/dev"
}
echo "SERVER='private.example'
PORT='443'
PASSWORD='sensitive'
LAN='bridge0'" >"$base/settings.conf"
echo 20261230 >"$fs/run/date"
for model in t9 t10 a10 linkzone2 tmohs1 turbo2; do
    echo "$model" >"$base/model"
    initial=$(insights stats)
    for key in rxRate txRate today month signal carrier radio battery temperature charging reason6; do expect "$initial" "$key=unknown"; done
done
cat >"$net/route" <<'EOF2'
Iface Destination Gateway Flags RefCnt Use Metric Mask MTU Window IRTT
wlan0 00000000 00000000 0001 0 0 1 00000000
rmnet0 00000000 00000000 0001 0 0 10 00000000
rmnet_data0 00000000 00000000 0003 0 0 5 00000000
wwan0 00000000 00000000 0000 0 0 1 00000000
EOF2
reading 70 4294967290 201
[ -z "$(insights tick)" ] && [ ! -e "$run/traffic.lock" ] && [ ! -e "$base/usage" ] || exit 1
reading 80 4294968290 2201
# Long counters on older kernels may have no leading space after the colon.
sed -i 's/rmnet_data0: /rmnet_data0:/' "$net/dev"
sample=$(insights stats)
expect "$sample" rxRate=100
expect "$sample" txRate=200
expect "$sample" today=3000
expect "$sample" month=3000
[ "$sample" = "$(insights stats)" ]
# Reset counters on reconnect. Never add a huge wrapped count.
reading 90 10 50
expect "$(insights stats)" rxRate=unknown
reading 100 210 250
expect "$(insights stats)" today=3400
[ ! -e "$base/usage" ]
# Hourly checkpoint, overnight, restart and month rollover.
reading 3700 1210 2250
insights tick
[ "$(cat "$base/usage")" = '20261230 6400 6400' ]
reading 3900 1220 2260
insights tick
[ "$(cat "$base/usage")" = '20261230 6400 6400' ]
echo 20261231 >"$fs/run/date"
reading 3920 1230 2280
midnight=$(insights stats)
expect "$midnight" today=30
expect "$midnight" month=6450
rm "$run/traffic"
reading 2 50 120
expect "$(insights stats)" month=6450
echo 20270101 >"$fs/run/date"
reading 12 100 170
expect "$(insights stats)" month=100
# Don't touch flash when installation has the lock.
mkdir "$run.install"
reading 3700 150 220
insights tick
[ "$(cat "$base/usage")" = '20270101 100 100' ]
rmdir "$run.install"
reading 3720 200 270
insights tick
[ "$(cat "$base/usage")" = '20270101 300 300' ]
# A writer killed between sample and rename must not permanently block stats.
mkdir "$run/traffic.lock"
echo 999999999 >"$run/traffic.lock/pid"; echo private >"$run/traffic.lock/new"
reading 3740 4294967496 1270
expect "$(insights stats)" month=4294968596
[ ! -e "$run/traffic.lock" ]
echo 19700101 >"$fs/run/date"
expect "$(insights stats)" month=unknown
echo 20270101 >"$fs/run/date"
echo Battery >"$bat/type"; echo 1 >"$bat/present"
echo 0 >"$bat/capacity"; echo Charging >"$bat/status"; echo 315 >"$bat/temp"
echo -101 >"$modem/signal_dbm"; echo 'AT&T' >"$modem/operator_name"
echo LTE >"$modem/network_type"
echo 'block carrier probe failed' >"$run/ipv6.state"
cat >"$net/arp" <<'EOF2'
192.168.0.10 0x1 0x2 11:22:33:44:55:66 * bridge0
192.168.0.11 0x1 0x2 aa:22:33:44:55:66 * bridge0
192.168.0.12 0x1 0x0 00:00:00:00:00:00 * bridge0
192.168.0.13 0x1 0x2 ab:22:33:44:55:66 * br-guest
192.168.0.14 0x1 0x2 cd:22:33:44:55:66 * bridge0
EOF2
cat >"$fs/tmp/dhcp.leases" <<'EOF2'
123 11:22:33:44:55:66 192.168.0.10 phone *
123 aa:22:33:44:55:66 192.168.0.13 private *
123 cd:22:33:44:55:66 192.168.0.14 <private> *
EOF2
sample=$(insights stats)
for item in signal=-101 'carrier=AT&T' radio=LTE battery=0 temperature=31.5 charging=1 'reason6=carrier probe failed'; do expect "$sample" "$item"; done
expect "$sample" "$(printf 'client=192.168.0.10\t11:22:33:44:55:66\tphone')"
expect "$sample" "$(printf 'client=192.168.0.11\taa:22:33:44:55:66\tunknown')"
[ "$(echo "$sample" | grep -c '^client=')" = 3 ]
private "$sample"
echo 'signal_dbm=-85
operator_name=T-Mobile
network_type=LTE+
private=secret' >"$run/radio"
echo -15 >"$bat/temp"
echo 'block IPv6 policy routing or TPROXY unavailable' >"$run/ipv6.state"
sample=$(insights stats)
expect "$sample" temperature=-1.5
expect "$sample" 'reason6=IPv6 policy routing or TPROXY unavailable'
echo 0 >"$bat/present"
sample=$(insights stats)
for item in signal=-85 carrier=T-Mobile radio=LTE+ battery=unknown charging=unknown temperature=unknown; do expect "$sample" "$item"; done
private "$sample"
cat >"$fs/bin/nslookup" <<'EOF2'
#!/bin/sh
echo private
test "$1" = example.org
EOF2
cat >"$run/mifiweb" <<'EOF2'
#!/bin/sh
echo private
test "$*" = 'ping private.example 443'
EOF2
cat >"$base/qformifi" <<'EOF2'
#!/bin/sh
echo 'running=1
client=1
firewall=0
server=private.example:443'
EOF2
chmod +x "$fs/bin/nslookup" "$run/mifiweb" "$base/qformifi"
diag=$(insights diagnose)
for val in dns=ok node=ok service=ok firewall=fail route=ok; do expect "$diag" "$val"; done
private "$diag"
case "$diag" in *192.168*|*client=*|*11:22*) exit 1 ;; esac
echo 'exit 1' >>"$run/mifiweb"; echo 'exit 1' >>"$fs/bin/nslookup"
echo 'block private' >"$run/ipv6.state"
: >"$net/route"
diag=$(insights diagnose)
for val in route=fail node=fail dns=fail reason6=unknown rxRate=unknown today=4294968596; do expect "$diag" "$val"; done
private "$diag"
cat >"$run/log" <<'EOF2'
private fragment
ss://sensitive
qformifi: firewall rules set
qformifi: waiting for private to get an address
qformifi: IPv6 auto: block (private)
qformifi: IPv6 auto: block (server probe failed)
qformifi: xray stopped, starting it again
qformifi: firewall rules set, private
EOF2
events=$(insights logs)
private "$events"
[ "$events" = 'Firewall rules applied
Waiting for LAN address
IPv6 server check failed
Proxy client restarted' ]
if insights unsupported; then exit 1; else [ "$?" = 2 ]; fi
echo "Insights tests passed: $SH"
