#!/bin/sh
# Sourced by the installer on the hotspot, before changing the installed copy.
# The setup script sets base, init and the three requested preferences.
# shellcheck disable=SC2154
reject() { echo "QforMiFi: ERROR: $*" >&2; exit 1; }

# Only identify product names and model numbers. A modem family can be shared
# by several manufacturers. RT410 is used by both the T10 and the A10.
board_id() {
    LC_ALL=C tr '\000' '\n' | LC_ALL=C awk '
        function add(id) { seen[id] = 1 }
        {
            s = " " toupper($0) " "
            gsub(/[^A-Z0-9]+/, " ", s)
            if (s ~ / (R717|FRANKLIN T9) /) add("t9")
            if (s ~ / FRANKLIN T10 /) add("t10")
            if (s ~ / FRANKLIN A10 /) add("a10")
            if (s ~ / RT410 /) rt = 1
            if (s ~ / (MW43TM|ALCATEL LINKZONE 2) /) add("linkzone2")
            if (s ~ / TMOHS1 /) add("tmohs1")
            if (s ~ / CT2MHS01 /) add("turbo2")
        }
        END {
            if (rt && !seen["t10"] && !seen["a10"]) add("rt410")
            for (id in seen) if (seen[id]) { count++; value = id }
            if (count > 1) print "conflict"
            else if (count) print value
        }'
}

identify() {
    for f in /proc/device-tree/model /sys/firmware/devicetree/base/model \
             /sys/devices/soc0/machine /etc/model /proc/cpuinfo; do
        [ -r "$f" ] || continue
        cat "$f"
        echo
    done | board_id
}

# One bounded key=value per line for the installer and the local control panel.
# Low readings are advisory. The installer checks the actual files separately.
free_kib() {
    df -k "$1" 2>/dev/null | awk '
        END { if (NF >= 4 && $(NF-2) ~ /^[0-9]+$/) print $(NF-2); else print "unknown" }
    '
}

engine_space_kib() {
    # Both engines are replaceable, but leave unrelated files out of the budget.
    for gz in "$1/qformifi/sslocal.gz" "$1/qformifi/xray.gz"; do
        [ -f "$gz" ] && [ ! -L "$gz" ] || continue
        du -k "$gz" 2>/dev/null
    done | awk '$1 ~ /^[0-9]+$/ { used += $1 } END { print used + 0 }'
}

resource_report() {
    # Optional paths allow unprivileged tests on synthetic device layouts.
    meminfo=${1:-/proc/meminfo}
    if [ ! -r "$meminfo" ]; then meminfo=/dev/null; fi
    LC_ALL=C awk -v data="$(free_kib "${2:-/data}")" -v run="$(free_kib "${3:-/run}")" \
        -v reclaim="$(engine_space_kib "${2:-/data}")" '
        $2 ~ /^[0-9]+$/ && $3 == "kB" { kb[$1] = $2 + 0 }
        END {
            source = "unknown"
            if ("MemAvailable:" in kb) {
                ram = kb["MemAvailable:"]
                source = "MemAvailable"
            } else if ("MemFree:" in kb) {
                ram = kb["MemFree:"] + kb["Buffers:"] + kb["Cached:"] + kb["SReclaimable:"] - kb["Shmem:"]
                if (ram < 0) ram = 0
                source = "estimate"
            }
            # Rough headroom for the compressed and unpacked client in /run,
            # plus runtime RAM. Report real free space separately from the budget.
            budget = data + reclaim
            if (source == "unknown" || data == "unknown" || run == "unknown") hint = "unknown"
            else if (ram >= 49152 && budget >= 7168 && run+0 >= 26624) hint = "xray"
            else if (ram >= 24576 && budget >= 5120 && run+0 >= 16384) hint = "ss"
            else hint = "low"
            print "ram_available_kib=" (source == "unknown" ? "unknown" : sprintf("%.0f", ram))
            print "ram_source=" source
            print "data_free_kib=" data
            print "run_free_kib=" run
            print "engine_hint=" hint
        }' "$meminfo"
}

sysv_available() {
    command -v update-rc.d >/dev/null && [ -d /etc/init.d ] && [ -w /etc/init.d ]
}

uses_xray() {
    awk -F= '/^METHOD=/ { m=$2; gsub(/[\047"\r]/, "", m); sub(/[ \t].*$/, "", m) }
        END { exit m != "vless" }' "$1"
}

# Read-only discovery before the wizard accepts a link or asks to install.
# Never send raw board files, credentials or settings to the computer.
wizard_inventory() {
    base=/data/qformifi
    seen=$(identify)
    saved='' boot='' profile=none
    if [ -f "$base/model" ]; then saved=$(cat "$base/model"); fi
    case "$saved" in t9|t10|a10|linkzone2|tmohs1|turbo2|'') ;; *) reject "Invalid saved model." ;; esac
    if [ -f "$base/boot" ]; then boot=$(cat "$base/boot"); fi
    case "$boot" in sysv|manual|'') ;; *) reject "Invalid saved startup mode." ;; esac
    if [ -s "$base/settings.conf" ]; then
        if uses_xray "$base/settings.conf"; then profile=xray; else profile=ss; fi
    fi
    printf 'detected=%s\nsaved=%s\nboot=%s\nprofile=%s\n' "$seen" "$saved" "$boot" "$profile"
    if sysv_available; then echo sysv=yes; else echo sysv=no; fi
    resource_report /proc/meminfo /data /run
}

select_model() {
    # Arguments are the detected, requested and previously installed models.
    if [ -n "$2" ] && [ -n "$3" ] && [ "$2" != "$3" ]; then
        reject "MIFI_MODEL disagrees with the installed model."
    fi
    model=${2:-${3:-$1}}
    case "$1" in
        conflict) reject "Conflicting model identifiers. Check the device label." ;;
        rt410) case "$model" in t10|a10) ;; *) reject "RT410: set MIFI_MODEL=t10 or MIFI_MODEL=a10 after checking the carrier." ;; esac ;;
        ''|"$model") ;;
        *) reject "MIFI_MODEL disagrees with the detected device." ;;
    esac
    case "$model" in
        t9|t10|linkzone2|tmohs1|a10|turbo2) ;;
        *) reject "Check the device label and set MIFI_MODEL to t9, t10, linkzone2, tmohs1, a10 or turbo2." ;;
    esac
}

# Never guess between guest and primary networks. Do not select the modem.
choose_lan() {
    requested=$1
    endpoint=$2
    if [ -n "$requested" ]; then
        case "$requested" in
            -*|.*|lo|rmnet*|rev_rmnet*|wwan*|ppp*|lte*|*[!A-Za-z0-9_.-]*) reject "Invalid MIFI_LAN." ;;
        esac
        [ "${#requested}" -le 15 ] || reject "Interface name too long."
        set -- "$requested"
    else
        set -- bridge0 br0 br-lan wlan0 ap0
    fi
    selected='' count=0
    for dev in "$@"; do
        addr=$(ip -4 addr show dev "$dev" 2>/dev/null | sed -n 's/^ *inet \([0-9.]*\).*/\1/p' | head -n 1)
        case "$addr" in 10.*|192.168.*|172.1[6-9].*|172.2[0-9].*|172.3[01].*) ;; *) continue ;; esac
        if [ -n "$endpoint" ] && [ "$endpoint" != "$addr" ] && [ -z "$requested" ]; then continue; fi
        selected=$dev
        count=$((count+1))
    done
    [ "$count" = 1 ] || reject "No unique LAN with private IPv4. Check the main Wi-Fi and set MIFI_LAN."
    routes=$(ip -4 route show) || reject "Cannot inspect the default route."
    if printf '%s\n' "$routes" | awk -v dev="$selected" '
        $1 == "default" { for (i=2; i<NF; i++) if ($i=="dev" && $(i+1)==dev) found=1 }
        END {exit !found}'; then
        reject "The selected interface carries the default route."
    fi
    echo "$selected"
}

configure_device() {
    [ "$(id -u)" = 0 ] || reject "Run on the hotspot as root."
    for dir in /data /run; do
        [ -d "$dir" ] && [ -w "$dir" ] || reject "Need writable $dir."
    done
    [ ! -L "$base" ] && [ ! -L /run/qformifi ] || reject "Unexpected symlink."
    saved=''
    if [ -f "$base/model" ]; then saved=$(cat "$base/model")
    fi
    select_model "$(identify)" "$requested_model" "$saved"

    if [ -z "$boot" ] && [ -f "$base/boot" ]; then boot=$(cat "$base/boot"); fi
    boot=${boot:-sysv}
    case "$boot" in
        sysv) sysv_available ||
                reject "No writable SysV startup. Use MIFI_BOOT=manual for manual startup." ;;
        manual) if [ -e "$init" ]; then
                    command -v update-rc.d >/dev/null && [ -w /etc/init.d ] ||
                        reject "Cannot disable the previous startup entry."
                fi ;;
        *) reject "Use MIFI_BOOT=sysv or manual." ;;
    esac
    endpoint=''
    saved_lan=''
    if [ -s "$base/settings.conf" ]; then
        saved_lan=$(sed -n "s/^LAN='\([A-Za-z0-9_.-]*\)'.*/\1/p" "$base/settings.conf" | tail -n 1)
        requested_lan=${requested_lan:-$saved_lan}
        [ -n "$requested_lan" ] || reject "Cannot read LAN from settings.conf. Set MIFI_LAN."
    fi
    if [ -n "${SSH_CONNECTION:-}" ]; then endpoint=$(printf '%s\n' "$SSH_CONNECTION" | awk '{print $3}'); fi
    lan=$(choose_lan "$requested_lan" "$endpoint") || exit 1
    echo "QforMiFi: model=$model LAN=$lan boot=$boot"
    echo "$model" >model
    echo "$boot" >boot
}
