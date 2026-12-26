#!/bin/sh
# Local, read-only layout report. No root or network needed.
# Report only bounded values. Never dump board files, addresses or credentials.
LC_ALL=C
export LC_ALL

# Keep the paths separate so tests can run on synthetic directory trees.
present() {
    if [ -d "$1" ]; then echo present; else echo missing; fi
}

space() {
    if [ ! -d "$1" ] || ! command -v awk >/dev/null; then echo unknown; return; fi
    df -k "$1" 2>/dev/null | awk '
        END { if (NF >= 4 && $(NF-2) ~ /^[0-9]+$/) print $(NF-2); else print "unknown" }
    '
}

report() {
    echo "QforMiFi layout report only. This does not confirm model or install support."
    case "$(uname -m 2>/dev/null)" in
        armv7l|armv8l) arch=arm32 ;;
        aarch64) arch=arm64 ;;
        mips*) arch=mips ;;
        *) arch=other-or-unknown ;;
    esac
    printf 'kernel_arch=%s\n' "$arch"
    for dev in bridge0 br0 br-lan wlan0 ap0; do
        printf '%s=%s\n' "$dev" "$(present "$1/sys/class/net/$dev")"
    done
    printf 'init.d=%s\n' "$(present "$1/etc/init.d")"
    for dir in data run; do
        printf '%s_free_KiB=%s\n' "$dir" "$(space "$1/$dir")"
    done
    ram=unknown
    if [ -r "$1/proc/meminfo" ] && command -v awk >/dev/null; then
        ram=$(awk '$1 == "MemTotal:" && $2 ~ /^[0-9]+$/ {print $2; exit}' "$1/proc/meminfo")
    fi
    printf 'ram_total_KiB=%s\n' "${ram:-unknown}"
    missing=''
    for tool in ip iptables ip6tables dnsmasq update-rc.d gzip tar sed grep awk; do
        if ! command -v "$tool" >/dev/null 2>&1; then missing="${missing:+$missing }$tool"; fi
    done
    printf 'missing_tools=%s\n' "${missing:-none}"
    echo 'untested=ARM_binary,TPROXY,policy_routing,LTE_reconnect,boot,rollback'
}

report ""
