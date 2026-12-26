#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/fs/proc" "$work/fs/data" "$work/fs/etc/init.d" "$work/fs/sys/class/net/bridge0" "$work/fs/sys/class/net/br0"
printf 'MemTotal: 127000 kB\nMemAvailable: 41350 kB\nOther: PRIVATE\n' >"$work/fs/proc/meminfo"
mkdir -p "$work/fs/proc/193" "$work/fs/run/qformifi"
echo 193 >"$work/fs/run/qformifi/sslocal.pid"
echo 193 >"$work/fs/run/qformifi/xray.pid"
echo sslocal >"$work/fs/proc/193/comm"
printf 'Name: PRIVATE\nVmHWM: 13200 kB\nVmRSS: 10890 kB\n' >"$work/fs/proc/193/status"
sed '/^report ""$/d' tools/hotspot-check.sh >"$work/functions"
# shellcheck disable=SC1091
. "$work/functions"
uname() { echo armv7l; }
df() { printf 'Volume\nPRIVATE 1000 400 600 40%% /data\n'; }
first=$(report "$work/fs")
for item in kernel_arch=arm32 br0=present br-lan=missing wlan0=missing ap0=missing bridge0=present init.d=present data_free_KiB=600 run_free_KiB=600 ram_total_KiB=127000 ram_available_KiB=41350 ss_peak_KiB=13200 xray_peak_KiB=unknown; do
    echo "$first" | grep -Fxq "$item"
done
uname() { echo PRIVATE; }
df() { return 1; }
printf 'MemTotal: PRIVATE\nMemAvailable: 123456789012345 kB\n' >"$work/fs/proc/meminfo"
echo xray >"$work/fs/proc/193/comm"
rmdir "$work/fs/sys/class/net/bridge0" "$work/fs/sys/class/net/br0"
second=$(report "$work/fs")
for item in kernel_arch=other-or-unknown bridge0=missing data_free_KiB=unknown ram_total_KiB=unknown ram_available_KiB=unknown ss_peak_KiB=unknown xray_peak_KiB=13200; do
    echo "$second" | grep -Fxq "$item"
done
echo ../proc/193 >"$work/fs/run/qformifi/xray.pid"
[ "$(peak_kib "$work/fs" xray)" = unknown ]
rm "$work/fs/run/qformifi/xray.pid"
ln -s sslocal.pid "$work/fs/run/qformifi/xray.pid"
[ "$(peak_kib "$work/fs" xray)" = unknown ]
echo xray >"$work/fs/proc/193/comm"
echo 'VmHWM: PRIVATE kB' >"$work/fs/proc/193/status"
[ "$(memory_kib "$work/fs/proc/193/status" VmHWM)" = unknown ]
case "$first$second" in *PRIVATE*|*123456789012345*) exit 1 ;; esac
echo 'hotspot report tests passed'
