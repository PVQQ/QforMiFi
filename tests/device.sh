#!/bin/sh
# Synthetic board, LAN and boot-selection tests. No privileges or network.
# select_model sets model in the sourced file.
# shellcheck disable=SC2154
set -eu
cd "$(dirname "$0")/.."
# shellcheck disable=SC1091
. ./qformifi/device.sh

expect() {
    if [ "$1" != "$2" ]; then echo "expected '$1', got '$2'" >&2; exit 1; fi
}
refuses() {
    if ( "$@" ) >/dev/null 2>&1; then echo "unexpected success: $*" >&2; exit 1; fi
}
while read -r expected text; do
    expect "$expected" "$(printf '%s\000' "$text" | board_id)"
done <<'CASES'
t9 Franklin R717
t10 FRANKLIN T10 RT410
a10 Franklin A10 (RT410)
rt410 Hardware: Qualcomm RT410
linkzone2 alcatel mw43tm
tmohs1 TMOHS1
turbo2 Wingtech CT2MHS01
conflict R717 and RT410
conflict CT2MHS01 TMOHS1
CASES
for id in T9 T10 'Qualcomm MDM9207' MDM9607 MW43TM2 MW41 R7170 TMOHS12 XRT410; do
    expect '' "$(echo "$id" | board_id)"
done
for id in t9 a10 t10 linkzone2 tmohs1 turbo2; do
    select_model "$id" '' ''; expect "$id" "$model"
    select_model '' "$id" ''; expect "$id" "$model"
    select_model '' '' "$id"; expect "$id" "$model"
done
select_model rt410 '' t10; expect t10 "$model"
select_model rt410 a10 ''; expect a10 "$model"
refuses select_model rt410 '' ''
refuses select_model rt410 linkzone2 ''
refuses select_model t9 t10 ''
refuses select_model conflict t9 t9
refuses select_model '' '' ''
refuses select_model '' 't9;exit' ''
refuses select_model '' t9 tmohs1

# Include exact advisory boundaries and an older kernel without MemAvailable.
tmp=$(mktemp -d)
trap 'rm -rf "${tmp:?}"' EXIT
df() {
    case "$2" in
        /data|"$tmp/data") available=$data ;;
        /run) available=$run ;;
        *) return 1 ;;
    esac
    printf 'tmpfs 65536 0 %s 0%% %s\n' "$available" "$2"
}
data=7168 run=26624
mem=$tmp/meminfo
hint() { resource_report "$mem" | sed -n 's/^engine_hint=//p'; }
printf 'MemFree: 1 kB\nMemAvailable: 49152 kB\nCached: 1234 kB\n' >"$mem"
expect 'ram_available_kib=49152
ram_source=MemAvailable
data_free_kib=7168
run_free_kib=26624
engine_hint=xray' "$(resource_report "$mem")"
expect ss "$(data=7167 hint)"
expect ss "$(run=26623 hint)"
expect low "$(run=16383 hint)"
expect low "$(data=5119 hint)"
expect unknown "$(data=bad hint)"
mkdir -p "$tmp/data/qformifi"
touch "$tmp/data/qformifi/xray.gz"
du() { printf '6452\t%s\n' "$2"; }
expect 'ram_available_kib=49152
ram_source=MemAvailable
data_free_kib=1536
run_free_kib=26624
engine_hint=xray' "$(data=1536 resource_report "$mem" "$tmp/data")"
mv "$tmp/data/qformifi/xray.gz" "$tmp/data/qformifi/unrelated.gz"
ln -s unrelated.gz "$tmp/data/qformifi/sslocal.gz"
expect low "$(data=1536 resource_report "$mem" "$tmp/data" | sed -n 's/^engine_hint=//p')"
cat >"$mem" <<'MEM'
MemFree: 23456 kB
Buffers: 128 kB
Cached: 1000 kB
SwapCached: 99999 kB
Shmem: 16 kB
SReclaimable: 8 kB
MEM
expect 'ram_available_kib=24576
ram_source=estimate
data_free_kib=5120
run_free_kib=16384
engine_hint=ss' "$(data=5120 run=16384 resource_report "$mem")"
echo 'MemAvailable: 24575 kB' >"$mem"
expect low "$(hint)"
echo 'MemFree: 123 kB' >"$mem"
echo 'Shmem: 1024 kB' >>"$mem"
expect 'ram_available_kib=0' "$(resource_report "$mem" | head -n 1)"
echo 'MemTotal: 120000 kB' >"$mem"
expect unknown "$(hint)"
expect 'ram_available_kib=unknown
ram_source=unknown
data_free_kib=unknown
run_free_kib=unknown
engine_hint=unknown' "$(resource_report "$tmp/missing" nowhere nowhere)"

echo "METHOD='vless'" >"$tmp/settings"
uses_xray "$tmp/settings"
echo "METHOD='aes-256-gcm'" >>"$tmp/settings"
refuses uses_xray "$tmp/settings"

ip() {
    if [ "$2" = route ]; then echo "default via 10.0.0.1 dev rmnet0"; return; fi
    case "$5" in
        bridge0) [ -z "${MULTI:-}" ] || echo "    inet 192.168.8.1/24" ;;
        br0) echo "    inet 192.168.0.1/24" ;;
        lan1) echo "    inet 172.16.1.1/24" ;;
        rmnet0|ppp0) echo "    inet 10.1.1.1/24" ;;
        ap0) echo "    inet 198.51.100.5/24" ;;
        *) return 1 ;;
    esac
}
expect br0 "$(choose_lan '' '')"
MULTI=1
expect bridge0 "$(choose_lan '' 192.168.8.1)"
expect br0 "$(choose_lan '' 192.168.0.1)"
expect lan1 "$(choose_lan lan1 '')"
refuses choose_lan '' ''
refuses choose_lan '' 10.1.1.1
for bad in wwan0 rmnet0 ppp0 ap0 '..' -o 'br0;date' wlan7; do refuses choose_lan "$bad" ''; done
ip() {
    if [ "$2" = route ]; then echo "default dev br0"; else echo " inet 192.168.0.1/24"; fi
}
refuses choose_lan br0 ''
echo 'device tests passed'
