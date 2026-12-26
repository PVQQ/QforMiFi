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
        END { if (NF >= 4 && $(NF-2) ~ /^[0-9]+$/ && length($(NF-2)) <= 9) print $(NF-2); else print "unknown" }
    '
}

memory_kib() {
    if [ -r "$1" ] && command -v awk >/dev/null; then
        value=$(awk -v key="$2:" '$1 == key && $2 ~ /^[0-9]+$/ && length($2) <= 9 && $3 == "kB" {print $2; exit}' "$1" 2>/dev/null) || value=''
        if [ -n "$value" ]; then echo "$value"; return; fi
    fi
    echo unknown
}

# Only inspect a running client's resident high-water mark, never its arguments.
peak_kib() {
    pidfile="$1/run/qformifi/$2.pid"
    if [ -f "$pidfile" ] && [ ! -L "$pidfile" ] && IFS= read -r pid 2>/dev/null <"$pidfile"; then
        case "$pid" in
            ''|0*|*[!0-9]*|????????*) ;;
            *)
                if IFS= read -r comm 2>/dev/null <"$1/proc/$pid/comm" && [ "$comm" = "$2" ]; then
                    memory_kib "$1/proc/$pid/status" VmHWM
                    return
                fi ;;
        esac
    fi
    echo unknown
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
    printf 'ram_total_KiB=%s\n' "$(memory_kib "$1/proc/meminfo" MemTotal)"
    printf 'ram_available_KiB=%s\n' "$(memory_kib "$1/proc/meminfo" MemAvailable)"
    printf 'ss_peak_KiB=%s\n' "$(peak_kib "$1" sslocal)"
    printf 'xray_peak_KiB=%s\n' "$(peak_kib "$1" xray)"
    missing=''
    for tool in ip iptables ip6tables dnsmasq update-rc.d gzip tar sed grep awk; do
        if ! command -v "$tool" >/dev/null 2>&1; then missing="${missing:+$missing }$tool"; fi
    done
    printf 'missing_tools=%s\n' "${missing:-none}"
    echo 'untested=ARM_binary,TPROXY,policy_routing,LTE_reconnect,boot,rollback'
}

report ""
