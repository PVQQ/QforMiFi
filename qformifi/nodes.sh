#!/bin/sh
# The list omits secrets. Only the single-node editor may fetch a saved link
# by ID. Keep current/export private to the encrypted backup path.
# Import accepts data, never shell assignments. Writes use one atomic rename.
set -eu
umask 077
export LC_ALL=C
base=${MIFI_BASE:-/data/qformifi}
run=${MIFI_RUN:-/run/qformifi}
db=$base/nodes.db
state=$run/node.failures
tab=$(printf '\t')
action=${1:-}
[ ! -L "$db" ] && [ ! -L "$run" ] && [ ! -L "$base" ] || exit 7

# Called once per minute independently of the proxy supervisor.
if [ "$action" = failover ]; then
    [ -f "$db" ] && [ "$(head -n 1 "$db")" = "auto${tab}1" ] || exit 0
    [ ! -d "$run.install" ] && [ ! -d "$run/lock" ] || exit 0
fi

# Serialize node selections and failover. Database writes also exclude the
# installer's backup/restore transaction. --node takes its own installer lock.
stage='' work='' held=no
cleanup() {
    trap - EXIT
    trap '' HUP INT TERM
    if [ "$held" = yes ]; then rmdir "$run.install" || :; fi
    if [ -n "$stage" ]; then rm -f "$stage"; fi
    if [ -n "$work" ]; then rm -rf "${work:?}"; fi
    rmdir "$run/nodes.lock" || :
}
mkdir "$run/nodes.lock" 2>/dev/null || exit 4
trap cleanup EXIT
trap 'exit 1' HUP INT TERM
if [ -d "$run/snapshot.lock" ] && [ "${MIFI_SNAPSHOT:-}" != yes ]; then
    if [ "$action" = failover ]; then exit 0; fi
    exit 4
fi
work=$(mktemp -d "$run/nodes.XXXXXX")
store() {
    mkdir "$run.install" 2>/dev/null || exit 4
    held=yes
    stage=$(mktemp "$base/.nodes.XXXXXX")
    cat "$work/next" >"$stage"
    cmp -s "$stage" "$work/next" || exit 1
    mv -f "$stage" "$db"
    stage=''
    rm -f "$state"
    rmdir "$run.install"
    held=no
}

# Recreate one canonical link from installer fields. Never source settings or
# put a link in argv. The base64url encoder also works without a base64 applet.
canonical() {
    awk '
    function encode(s,   a, i, n, bits, v, out) {
        a = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
        for (i = 1; i < 256; i++) byte[sprintf("%c", i)] = i
        for (i = 1; i <= length(s); i++) {
            n = n * 256 + byte[substr(s, i, 1)]
            bits += 8
            while (bits >= 6) {
                bits -= 6
                v = bits == 4 ? 16 : bits == 2 ? 4 : bits == 6 ? 64 : 1
                out = out substr(a, int(n / v) + 1, 1)
                n %= v
            }
        }
        if (bits) out = out substr(a, n * (bits == 2 ? 16 : 4) + 1, 1)
        return out
    }
    /^(SERVER|PORT|PASSWORD|METHOD|SNI|PUBLIC_KEY|SHORT_ID|FINGERPRINT)=/ {
        key = substr($0, 1, index($0, "=")-1)
        sub(/^[^=]*=/, "")
        sub(/\r$/, "")
        if ($0 !~ /^\047[^\047]*\047[ \t]*(#.*)?$/ || key in field) { bad = 1; exit }
        sub(/^\047/, ""); sub(/\047.*/, "")
        field[key] = $0
    }
    END {
        host = field["SERVER"]; method = field["METHOD"]; pw = field["PASSWORD"]
        if (bad || !length(pw) || host !~ /^[A-Za-z0-9.:-]+$/ || field["PORT"] !~ /^[0-9]+$/) exit 1
        if (index(host, ":")) host = "[" host "]"
        addr = "@" host ":" (field["PORT"]+0)
        if (method == "vless") {
            link = "vless://" pw addr "?type=tcp&encryption=none&security=reality&flow=xtls-rprx-vision"
            link = link "&sni=" field["SNI"] "&fp=" field["FINGERPRINT"] "&pbk=" field["PUBLIC_KEY"] "&sid=" field["SHORT_ID"]
        } else link = "ss://" encode(method ":" pw) addr
        if (length(link) > 8192 || link ~ /[[:cntrl:]]/) exit 1
        print link
    }'
}

normalize() {
    sh "$base/update.sh" --parse >"$work/parsed" 2>/dev/null || return 1
    canonical <"$work/parsed" >"$work/link" || return 1
}
read_current() {
    canonical <"$base/settings.conf" >"$work/current" || exit 7
    normalize <"$work/current" && cmp -s "$work/current" "$work/link" || exit 7
}

# Reject embedded NULs and unexpected separators before passing data through
# shell variables. Read at most one byte beyond the allowed request size.
request() {
    head -c "$(($1 + 1))" >"$work/input"
    [ "$(wc -c <"$work/input")" -le "$1" ] || exit 2
    tr -d '\000-\010\013-\037\177' <"$work/input" >"$work/clean"
    cmp -s "$work/input" "$work/clean" || exit 2
    awk '{print}' "$work/input" >"$work/lines"
}
validate() {
    awk -F '\t' '
        NR == 1 { if ($0 !~ /^auto\t[01]$/) exit 1; next }
        NF != 3 || $1 !~ /^([1-9]|1[0-2])$/ || seen[$1]++ {exit 1}
        !length($2) || length($2)>96 || $2 ~ /^ | $/ {exit 1}
        !length($3) || length($3)>8192 || dup[$3]++ {exit 1}
        END { if (!NR || NR>13) exit 1 }
    ' "$1" || exit 2
}
import_data() {
    request 100000
    validate "$work/lines"
    {
        read -r header
        printf '%s\n' "$header" >"$work/next"
        while IFS="$tab" read -r id name link; do
            printf '%s\n' "$link" | normalize || exit 2
            printf '%s\t%s\t' "$id" "$name" >>"$work/next"
            cat "$work/link" >>"$work/next"
        done
    } <"$work/lines"
    validate "$work/next"
    if [ "$action" = import ]; then store; fi
}

# First use preserves the profile selected at installation, including when
# adding the first spare. An explicitly emptied library remains empty.
initialize() {
    if [ ! -e "$db" ]; then
        read_current
        printf 'auto\t0\n1\tOriginal\t' >"$work/next"
        cat "$work/current" >>"$work/next"
        store
    fi
    [ -f "$db" ] || exit 7
    validate "$db"
}
select_node() {
    request 4
    [ "$(wc -l <"$work/lines")" -eq 1 ] || exit 2
    id=$(cat "$work/lines")
    case "$id" in [1-9]|1[0-2]) ;; *) exit 2 ;; esac
    awk -F '\t' -v n="$id" '$1 == n {print $3}' "$db" >"$work/link"
    [ -s "$work/link" ] || exit 5
}
put() {
    request 8300
    awk -F '\t' 'END {exit !(NR==1 && NF==3 && $1 ~ /^([0-9]|1[0-2])$/ &&
        length($2) && length($2)<=96 && $2 !~ /^ | $/ && length($3)<=8192)}' "$work/lines" || exit 2
    IFS="$tab" read -r id name link <"$work/lines"
    if [ "$id" = 0 ]; then
        id=$(awk -F '\t' 'NR>1 {used[$1]=1} END {for (i=1;i<=12;i++) if (!used[i]) {print i; break}}' "$db")
        [ -n "$id" ] || exit 5
        [ -n "$link" ] || exit 2
    else
        awk -F '\t' -v n="$id" '$1==n {print $3}' "$db" >"$work/link"
        [ -s "$work/link" ] || exit 5
    fi
    if [ -n "$link" ]; then printf '%s\n' "$link" | normalize || exit 2; fi
    awk -F '\t' -v n="$id" '$1!=n' "$db" >"$work/next"
    printf '%s\t%s\t' "$id" "$name" >>"$work/next"
    cat "$work/link" >>"$work/next"
    validate "$work/next"
    store
}

# Only the endpoint of a saved node goes to the bounded TCP probe. The
# measurement is connect time, not proof of proxy authentication or throughput.
ping_link() {
    endpoint=$(awk -F '@' 'NF==2 {sub(/[?].*/, "", $2); print $2}' "$1")
    host=${endpoint%:*}; port=${endpoint##*:}
    host=${host#\[}; host=${host%\]}
    case "$host" in ''|-*|*[!A-Za-z0-9.:-]*) return 1 ;; esac
    case "$port" in ''|*[!0-9]*) return 1 ;; esac
    "$run/mifiweb" ping "$host" "$port"
}
apply() {
    sh "$base/update.sh" --node <"$work/link" >/dev/null 2>&1 || exit "$?"
}
running_pid() {
    pid=$(cat "$run/main.pid" 2>/dev/null) || return 1
    case "$pid" in ''|*[!0-9]*) return 1 ;; esac
    tr '\0' ' ' <"/proc/$pid/cmdline" | grep -Fq -e "$base/qformifi main" || return 1
    printf '%s\n' "$pid"
}

has_uplink() {
    lan=$(cat "$run/lan" 2>/dev/null) || return 1
    [ -n "$lan" ] || return 1
    { ip -4 route show 2>/dev/null || :; ip -6 route show 2>/dev/null || :; } |
        awk -v lan="$lan" '
            ($1=="default" || $1=="0.0.0.0/0" || $1=="::/0") && !/linkdown/ {
                for (i=2; i<NF; i++) if ($i=="dev" && $(i+1)!=lan && $(i+1)!="lo") ok=1
            }
            END {exit !ok}'
}

failover() {
    main=$(running_pid) || { rm -f "$state"; return 0; }
    read -r uptime _ </proc/uptime
    now=${uptime%%.*}
    previous='' count=0 until_time=0
    if [ -s "$state" ]; then
        read -r previous count until_time <"$state"
        [ "$now" -ge "$until_time" ] || return 0
        if [ "$main" != "$previous" ]; then count=0; fi
    fi
    has_uplink || { rm -f "$state"; return 0; }
    read_current
    # Ignore untracked profiles and alternate credentials on the same endpoint.
    awk -F '\t' '
        function endpoint(s) {sub(/^[^@]+@/, "", s); sub(/[?].*/, "", s); return tolower(s)}
        NR==1 {cur=$0; next}
        $3==cur {matched=1; next}
        substr($3,1,3)==substr(cur,1,3) && endpoint($3)!=endpoint(cur) {print $3}
        END {if (!matched) exit 1}
    ' "$work/current" "$db" >"$work/spares" || { rm -f "$state"; return 0; }
    if [ ! -s "$work/spares" ] || ping_link "$work/current" >/dev/null 2>&1; then
        rm -f "$state"
        return 0
    fi
    count=$((count + 1))
    printf '%s %s 0\n' "$main" "$count" >"$state"
    [ "$count" -ge 3 ] || return 0
    # No reachable backup means there may be no LTE. Never churn the proxy.
    while IFS= read -r link; do
        printf '%s\n' "$link" >"$work/link"
        ping_link "$work/link" >/dev/null 2>&1 || continue
        [ "$(running_pid)" = "$main" ] && [ ! -d "$run.install" ] && [ ! -d "$run/lock" ] || return 0
        has_uplink || { rm -f "$state"; return 0; }
        canonical <"$base/settings.conf" >"$work/latest" && cmp -s "$work/latest" "$work/current" || return 0
        printf '%s 0 %s\n' "$main" "$((now+300))" >"$state"
        MIFI_REQUIRE_PID=$main
        export MIFI_REQUIRE_PID
        apply
        printf '%s\n' 'qformifi: selected a reachable backup after three failed TCP checks' >>"$run/log"
        return 0
    done <"$work/spares"
    rm -f "$state"
}

case "$action" in
    label)
        # Match the entire active profile, including the key. Unlike list,
        # a status read must not create the library or reset failover.
        if [ ! -e "$db" ]; then printf 'Original\n'; exit 0; fi
        [ -f "$db" ] || exit 7
        validate "$db"
        canonical <"$base/settings.conf" >"$work/current" || exit 7
        awk -F '\t' 'NR==1 {cur=$0; next}
            FNR>1 && $3==cur && $2 !~ /[[:cntrl:]]/ {print $2; exit}' "$work/current" "$db"
        exit 0 ;;
    current) read_current; cat "$work/current"; exit 0 ;;
    check|import) import_data; exit 0 ;;
    list|node|put|remove|use|ping|auto|export|failover) initialize ;;
    *) exit 2 ;;
esac
case "$action" in
    list)
        read_current
        awk -F '\t' 'BEGIN {OFS="\t"} NR==1 {cur=$0; next}
            FNR==1 {print; next} {print $1,$2,($3 ~ /^ss:/ ? "ss" : "xray"),($3==cur ? 1 : 0)}' "$work/current" "$db" ;;
    node) select_node; cat "$work/link" ;;
    put) put ;;
    remove) select_node; awk -F '\t' -v n="$id" '$1!=n' "$db" >"$work/next"; store ;;
    use) select_node; rm -f "$state"; apply ;;
    ping) select_node; ping_link "$work/link" ;;
    auto)
        request 2
        IFS= read -r flag <"$work/lines" || exit 2
        case "$flag" in 0|1) ;; *) exit 2 ;; esac
        printf 'auto\t%s\n' "$flag" >"$work/next"
        sed '1d' "$db" >>"$work/next"
        store ;;
    export) cat "$db" ;;
    failover) failover ;;
esac
