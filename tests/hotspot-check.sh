#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/fs/proc" "$work/fs/data" "$work/fs/etc/init.d" "$work/fs/sys/class/net/bridge0" "$work/fs/sys/class/net/br0"
printf 'MemTotal: 127000 kB\nOther: PRIVATE\n' >"$work/fs/proc/meminfo"
sed '/^report ""$/d' tools/hotspot-check.sh >"$work/functions"
# shellcheck disable=SC1091
. "$work/functions"
uname() { echo armv7l; }
df() { printf 'Volume\nPRIVATE 1000 400 600 40%% /data\n'; }
first=$(report "$work/fs")
for item in kernel_arch=arm32 br0=present br-lan=missing wlan0=missing ap0=missing bridge0=present init.d=present data_free_KiB=600 run_free_KiB=unknown ram_total_KiB=127000; do
    echo "$first" | grep -Fxq "$item"
done
uname() { echo PRIVATE; }
df() { return 1; }
printf 'MemTotal: PRIVATE\n' >"$work/fs/proc/meminfo"
rmdir "$work/fs/sys/class/net/bridge0" "$work/fs/sys/class/net/br0"
second=$(report "$work/fs")
for item in kernel_arch=other-or-unknown bridge0=missing data_free_KiB=unknown ram_total_KiB=unknown; do
    echo "$second" | grep -Fxq "$item"
done
case "$first$second" in *PRIVATE*) exit 1 ;; esac
echo 'hotspot report tests passed'
