#!/bin/sh
# Synthetic board, LAN and boot-selection tests. No privileges or network.
# select_model sets model in the sourced file.
# shellcheck disable=SC2154
set -eu
cd "$(dirname "$0")/.."
# shellcheck disable=SC1091
. ./qfort9/device.sh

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
