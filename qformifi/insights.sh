#!/bin/sh
# Local readings for authenticated users. All actions emit only known fields.
# No radio control, raw modem queries, MAC history or access to the vendor UI.
umask 077
export LC_ALL=C
base=${MIFI_BASE:-/data/qformifi}
run=${MIFI_RUN:-/run/qformifi}
fs=${MIFI_FS:-}  # synthetic root for tests
[ -d "$base" ] && [ -d "$run" ] || exit 1

# Only the selected cellular default interface counts. Never count both the
# upstream modem and the Wi-Fi bridge, or the underlying multiplexed device.
wan_device() {
    awk '
        $2=="00000000" && $8=="00000000" && $4~/[13579bBdDfF]$/ &&
        $1~/^(rmnet|wwan|lte|ppp|ccmni)[a-zA-Z0-9_.-]*$/ && length($1)<=15 &&
        $7~/^[0-9]+$/ && (!dev || $7+0<metric) {dev=$1; metric=$7+0}
        END {print dev}
    ' "$fs/proc/net/route" 2>/dev/null
}

# One RAM record: date, interface, uptime, rx, tx, today, month, last save,
# and down/up bytes per second. Only date and totals go to flash. A reboot
# or a different interface always starts a fresh baseline. Never fabricate
# pre-installation usage. Attribute a midnight sample to the new local day.
sample() (
    [ -n "$wan" ] && [ -n "$day" ] || exit 0
    IFS=' ' read -r now _ <"$fs/proc/uptime" || exit 0
    now=${now%%.*}
    case "$now" in ''|*[!0-9]*) exit 0 ;; esac
    guard=$run/traffic.lock
    [ ! -L "$guard" ] || exit 0
    if ! mkdir "$guard" 2>/dev/null; then
        # A forced exit may have left the previous writer's lock behind.
        [ -f "$guard/pid" ] && read -r owner <"$guard/pid" || exit 0
        case "$owner" in ''|*[!0-9]*) exit 0 ;; esac
        [ ! -d "/proc/$owner" ] || exit 0
        rm -f "$guard/new" "$guard/pid" && rmdir "$guard" && mkdir "$guard" || exit 0
    fi
    trap 'rm -f "$guard/pid" "$guard/new"; rmdir "$guard"' EXIT
    trap 'exit 1' HUP INT TERM
    echo $$ >"$guard/pid" || exit 0
    prev=''
    if [ -s "$run/traffic" ] && [ ! -L "$run/traffic" ]; then
        read -r prev <"$run/traffic"
    elif [ -f "$base/usage" ] && [ ! -L "$base/usage" ]; then
        read -r date0 today month <"$base/usage"
        prev="$date0 - 0 0 0 $today $month 0"
    fi
    # awk rather than shell arithmetic for counters above 4 GiB on ARM.
    awk -v old="$prev" -v dev="$wan" -v date="$day" -v t="$now" '
      {sub(/:/,": ")}
      $1==dev ":" && $2~/^[0-9]+$/ && $10~/^[0-9]+$/ {
        split(old, p, " ")
        if (p[6]~/^[0-9]+$/ && p[7]~/^[0-9]+$/ && p[7]+0>=p[6]+0) {
            if (date==p[1]) today=p[6]+0
            if (substr(date,1,6)==substr(p[1],1,6)) month=p[7]+0
        }
        down=up="unknown"
        if (p[2]==dev && t+0>=p[3]+0) {
            dt=t-p[3]
            if (dt==0 && date==p[1]) exit
            if ($2+0>=p[4]+0 && $10+0>=p[5]+0 && dt>0) {
                rx=$2-p[4]; tx=$10-p[5]
                today+=rx+tx; month+=rx+tx
                down=sprintf("%.0f",rx/dt); up=sprintf("%.0f",tx/dt)
            }
        }
        saved=(date==p[1] && p[8]+0<=t+0) ? p[8]+0 : 0
        printf "%s %s %s %.0f %.0f %.0f %.0f %.0f %s %s\n", date,dev,t,$2,$10,today,month,saved,down,up
        exit
      }' "$fs/proc/net/dev" >"$guard/new" || exit 0
    [ -s "$guard/new" ] || exit 0
    read -r date1 dev t rx tx today month saved down up <"$guard/new" || exit 0
    if [ "$((t-saved))" -ge 3600 ] || { [ "$saved" = 0 ] && [ -n "$prev" ] && [ "${prev%% *}" != "$day" ]; }; then
        # An installer or rollback owns persistent files while its lock exists.
        if [ ! -d "$run.install" ] && [ ! -L "$base/usage" ]; then
            new=$(mktemp "$base/.usage.XXXXXX") || new=''
            if [ -n "$new" ]; then
                if printf '%s %s %s\n' "$date1" "$today" "$month" >"$new" && mv -f "$new" "$base/usage"; then
                    printf '%s %s %s %s %s %s %s %s %s %s\n' "$date1" "$dev" "$t" "$rx" "$tx" "$today" "$month" "$t" "$down" "$up" >"$guard/new" || exit 0
                else rm -f "$new"; fi
            fi
        fi
    fi
    mv -f "$guard/new" "$run/traffic"
    exit 0
)

traffic() {
    sample 2>/dev/null
    [ "$action" != tick ] || return 0
    if [ -s "$run/traffic" ] && [ ! -L "$run/traffic" ]; then
        input=$run/traffic
    elif [ -f "$base/usage" ] && [ ! -L "$base/usage" ]; then
        input=$base/usage
    else input=/dev/null; fi
    awk -v dev="$wan" -v day="$day" '
        function value(v) {return (v~/^[0-9]+$/ && length(v)<19) ? v : "unknown"}
        NR==1 && day!="" {
            if (substr($1,1,6)==substr(day,1,6)) month=(NF==3?$3:$7)
            if ($1==day) {
                today=(NF==3?$2:$6)
                if ($2==dev && NF==10) {down=$9; up=$10}
            }
        }
        END {print "rxRate=" value(down) "\ntxRate=" value(up) "\ntoday=" value(today) "\nmonth=" value(month)}
    ' "$input"
}

# Power supply temperature is in tenths of a degree Celsius. A missing value
# must not turn into a plausible reading (notably 0% or 0 degrees).
battery() {
    capacity='' status='' temp=''
    for supply in "$fs"/sys/class/power_supply/*; do
        [ -f "$supply/type" ] && read -r type <"$supply/type" && [ "$type" = Battery ] || continue
        if [ -r "$supply/present" ] && read -r present <"$supply/present" && [ "$present" = 0 ]; then continue; fi
        [ ! -r "$supply/capacity" ] || read -r capacity <"$supply/capacity"
        [ ! -r "$supply/status" ] || read -r status <"$supply/status"
        [ ! -r "$supply/temp" ] || read -r temp <"$supply/temp"
        break
    done
    awk -v pct="$capacity" -v state="$status" -v temp="$temp" 'BEGIN {
        print "battery=" (pct~/^[0-9]+$/ && pct+0<=100 ? pct : "unknown")
        print "temperature=" (temp~/^-?[0-9]+$/ && temp+0>=-600 && temp+0<=1200 ? sprintf("%.1f",temp/10) : "unknown")
        print "charging=" (state=="Charging" ? "1" : state~/^(Discharging|Not charging|Full)$/ ? "0" : "unknown")
    }'
}

# No universal modem API exists across carrier builds. Only read explicit
# cellular measurements. A firmware adapter may publish the same three fields
# in a root-owned /run/qformifi/radio file. Never infer LTE from Wi-Fi RSSI.
radio() {
    {
        if [ -n "$wan" ]; then
            modem=$fs/sys/class/net/$wan/device
            for key in signal_dbm operator_name network_type; do
                if [ -f "$modem/$key" ] && read -r reading <"$modem/$key"; then
                    printf '%s=%s\n' "$key" "$reading"
                fi
            done
        fi
        if [ -f "$run/radio" ] && [ ! -L "$run/radio" ]; then head -c 512 "$run/radio"; fi
    } | awk -F= '
        BEGIN {sig=name=rat="unknown"}
        NF==2 && $1=="signal_dbm" && $2~/^-[0-9]+$/ && $2+0>=-160 && $2+0<=-1 {sig=$2}
        NF==2 && $1=="operator_name" && $2~/^[a-zA-Z0-9][a-zA-Z0-9 .&+_-]*$/ &&
            length($2)<=32 && $2!~/[0-9][0-9][0-9][0-9][0-9][0-9][0-9]/ {name=$2}
        NF==2 && $1=="network_type" && $2~/^(GSM|GPRS|EDGE|UMTS|HSPA[+]?|WCDMA|LTE[+]?|LTE-A|2G|3G|4G[+]?|5G|NR)$/ {rat=$2}
        END {print "signal=" sig "\ncarrier=" name "\nradio=" rat}
    '
}

reason6() {
    state=unknown
    if [ -f "$run/ipv6.state" ] && [ ! -L "$run/ipv6.state" ]; then
        read -r mode detail <"$run/ipv6.state"
        case "$mode $detail" in
            'proxy TCP and UDP passed'|'block checking'|'block no global LAN IPv6 or default route'|\
            'block carrier probe failed'|'block server probe failed'|'block probe failed or timed out'|\
            'block IPv6 policy routing or TPROXY unavailable'|'block IPv6 TPROXY unavailable'|\
            'block IPv6 listener unavailable'|'block probe unavailable') state=$detail ;;
        esac
    fi
    printf 'reason6=%s\n' "$state"
}

# Recent ARP neighbours on the selected LAN only. Match DHCP names on both
# address and MAC. Stale neighbour cache entries do not prove association.
clients() {
    [ -f "$fs/proc/net/arp" ] || return 0
    lan=$(sed -n "s/^LAN='\\([a-zA-Z0-9_.-]*\\)'$/\\1/p" "$base/settings.conf" | tail -n 1)
    [ -n "$lan" ] || return 0
    leases=/dev/null
    for source in /var/lib/misc/dnsmasq.leases /tmp/dhcp.leases /run/dnsmasq.leases /data/misc/dhcp/dnsmasq.leases; do
        if [ -f "$fs$source" ] && [ ! -L "$fs$source" ]; then leases=$fs$source; break; fi
    done
    awk -v lan="$lan" '
        FILENAME==ARGV[1] {
            if (FNR<=256 && $4~/^[A-Za-z0-9][A-Za-z0-9._-]*$/ && length($4)<=63)
                names[tolower($2),$3]=$4
            next
        }
        $6==lan && $3=="0x2" && $1~/^(10\.|192\.168\.|172\.(1[6-9]|2[0-9]|3[01])\.)[0-9.]+$/ &&
        length($1)<=15 && $4~/^[0-9a-fA-F:]+$/ && length($4)==17 && $4!="00:00:00:00:00:00" {
            mac=tolower($4); n=names[mac,$1]
            printf "client=%s\t%s\t%s\n",$1,mac,n=="" ? "unknown" : n
            if (++count>=64) exit
        }
    ' "$leases" "$fs/proc/net/arp"
}

diagnose() {
    route=unknown dns=unknown node=unknown service=unknown firewall=unknown
    if [ -r "$fs/proc/net/route" ]; then
        if [ -n "$wan" ]; then route=ok; else route=fail; fi
    fi
    # Read only selected fields from the CLI, never echo addresses or errors.
    if [ -x "$base/qformifi" ] && [ ! -d "$run/lock" ] && command -v timeout >/dev/null 2>&1; then
        health=$(timeout 4 "$base/qformifi" panel status 2>/dev/null | awk -F= '
            /^running=[01]$/ {r=$2}
            /^client=[01]$/ {c=$2}
            /^firewall=[01]$/ {f=$2}
            END {
                if (r!="" && c!="" && f!="") print (r=="1" && c=="1" ? "ok" : "fail"),(f=="1" ? "ok" : "fail")
            }')
        if [ -n "$health" ]; then service=${health% *}; firewall=${health#* }; fi
    fi
    if command -v timeout >/dev/null 2>&1; then
        if command -v "${fs:+$fs/bin/}nslookup" >/dev/null 2>&1; then
            if timeout 4 "${fs:+$fs/bin/}nslookup" example.org >/dev/null 2>&1; then dns=ok; else dns=fail; fi
        fi
        if [ -x "$run/mifiweb" ] && [ -f "$base/settings.conf" ]; then
            host=$(sed -n "s/^SERVER='\\([a-zA-Z0-9.:_-]*\\)'$/\\1/p" "$base/settings.conf" | tail -n 1)
            port=$(sed -n "s/^PORT='\\([0-9]*\\)'$/\\1/p" "$base/settings.conf" | tail -n 1)
            if [ -n "$host" ] && [ -n "$port" ]; then
                if timeout 5 "$run/mifiweb" ping "$host" "$port" >/dev/null 2>&1; then node=ok; else node=fail; fi
            fi
        fi
    fi
    printf 'dns=%s\nnode=%s\nservice=%s\nfirewall=%s\nroute=%s\n' "$dns" "$node" "$service" "$firewall" "$route"
}

# Map exact messages to fixed events. No substring or free text from the
# original log survives this boundary, including during a failed update.
logs() {
    [ -f "$run/log" ] && [ ! -L "$run/log" ] || return 0
    tail -n 120 "$run/log" | awk '
        /^qformifi: firewall rules set$/ {print "Firewall rules applied"}
        /^qformifi: could not set every firewall rule, trying again$/ {print "Firewall repair pending"}
        /^qformifi: (sslocal|xray) stopped, starting it again$/ {print "Proxy client restarted"}
        /^qformifi: waiting for [a-zA-Z0-9_.-]+ to get an address$/ {print "Waiting for LAN address"}
        /^qformifi: IPv6 auto: proxy \(TCP and UDP passed\)$/ {print "IPv6 routing enabled"}
        /^qformifi: IPv6 auto: block \(carrier probe failed\)$/ {print "IPv6 carrier check failed"}
        /^qformifi: IPv6 auto: block \(server probe failed\)$/ {print "IPv6 server check failed"}
        /^qformifi: IPv6 auto: block \(checking\)$/ {print "Checking IPv6"}
        /^qformifi: IPv6 auto: block \(probe failed or timed out\)$/ {print "IPv6 check timed out"}
        /^qformifi: IPv6 auto: block \(no global LAN IPv6 or default route\)$/ {print "No IPv6 address or route"}
        /^qformifi: IPv6 auto: block \(IPv6 (policy routing or TPROXY|TPROXY|listener) unavailable\)$/ {print "IPv6 unsupported"}
        /^qformifi: IPv6 auto: block \(probe unavailable\)$/ {print "IPv6 check unavailable"}
    ' | tail -n 24
}

action=${1:-}
case "$action" in
    stats|tick|diagnose) ;;
    logs) logs; exit 0 ;;
    *) exit 2 ;;
esac
wan=$(wan_device) || wan=''
if [ -n "$fs" ]; then day=''; [ -f "$fs/run/date" ] && read -r day <"$fs/run/date" || day=''
else day=$(date +%Y%m%d); fi
case "$day" in 20[2-9][0-9][01][0-9][0-3][0-9]) ;; *) day='' ;; esac
traffic
[ "$action" != tick ] || exit 0
battery 2>/dev/null
radio 2>/dev/null
reason6
if [ "$action" = stats ]; then clients 2>/dev/null; else diagnose; fi
