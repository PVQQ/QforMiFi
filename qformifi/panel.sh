#!/bin/sh
# Sourced by qformifi under its service lock. Shared by HTTPS and SSH.
# Only these fields may cross the connection. No settings file, logs or
# node credentials are returned. Lists use byte lengths, never shell syntax.
# shellcheck disable=SC2154,SC1091
panel_status() {
    load
    service=0 client=0 firewall=0 active=unknown rss=unknown
    running && service=1
    pid=$(pid_of "$engine")
    if alive "$pid" && gfw_ready; then
        client=1
        rss=$(awk '/^VmRSS:/ {print $2; exit}' "/proc/$pid/status" 2>/dev/null)
    fi
    if fw_ok; then firewall=1; fi
    if [ "$service" = 1 ] && [ "$firewall" = 1 ]; then
        case "$IPV6" in
            auto) active=$(awk 'NR==1 {print $1}' "$run/ipv6.state" 2>/dev/null) ;;
            *) active=$IPV6 ;;
        esac
    fi
    case "$SERVER" in *:*) endpoint="[$SERVER]:$PORT" ;; *) endpoint="$SERVER:$PORT" ;; esac
    printf 'version=%s\nmodel=%s\nboot=%s\n' "$version" "$(cat "$base/model")" "$(cat "$base/boot")"
    printf 'running=%s\nengine=%s\nclient=%s\nfirewall=%s\nrss=%s\n' "$service" "$engine" "$client" "$firewall" "$rss"
    printf 'ipv6=%s\nactive6=%s\ndefault=%s\nlan=%s\nserver=%s\n' "$IPV6" "${active:-unknown}" "$DEFAULT" "$LAN" "$endpoint"
    # A busy or unavailable node store must not interrupt the status report.
    if server_name=$(sh "$base/nodes.sh" label 2>/dev/null); then
        printf 'serverName=%s\n' "$server_name"
    fi
    if [ -f "$base/gfw.db" ]; then
        . "$base/gfw.sh"
        if gfw_info "$base/gfw.db"; then
            printf 'gfwCount=%s\ngfwDate=%s\n' "$gfw_count" "$gfw_date"
        fi
    fi
    . "$base/device.sh"
    resource_report
}

# A change detector for optimistic concurrency. No hash of a password or key.
list_revision() {
    for list in proxy.txt direct.txt; do
        [ -f "$base/$list" ] && [ ! -L "$base/$list" ] || return 1
        [ "$(wc -c <"$base/$list")" -le 32768 ] || return 1
    done
    first=$(md5sum <"$base/proxy.txt") && second=$(md5sum <"$base/direct.txt") || return 1
    value=$(printf '%s\n' "$first" "$second" "$DEFAULT" "$IPV6" | md5sum) || return 1
    printf '%s\n' "${value%% *}"
}

panel_rules() {
    load
    stamp=$(list_revision) || return 7
    printf '%s %s %s %s %s\n' "$stamp" "$DEFAULT" "$IPV6" "$(wc -c <"$base/proxy.txt")" "$(wc -c <"$base/direct.txt")"
    cat "$base/proxy.txt" "$base/direct.txt"
}

# Restore the complete old set when any publish or restart step fails.
finish_edit() {
    rc=$?
    trap - EXIT
    trap '' HUP INT
    trap : TERM
    if [ "$editing" = yes ]; then
        for file in $changed_files; do
            mv -f "$edit/old/$file" "$base/$file" || rc=8
        done
        if [ "$restarting" = yes ]; then
            (restart) >/dev/null 2>&1 || rc=8
        fi
    fi
    if [ -n "$edit" ] && [ "$rc" != 8 ]; then rm -rf "${edit:?}"; fi
    unlock
    rmdir "$run.install" 2>/dev/null
    exit "$rc"
}

panel_save() {
    # The installer takes its own lock before touching persistent files. Do
    # not wait for it while holding the service lock.
    mkdir "$run.install" 2>/dev/null || exit 4
    editing=no restarting=no edit='' changed_files='settings.conf proxy.txt direct.txt'
    trap finish_edit EXIT
    trap 'exit 1' HUP INT TERM
    if [ -d "$run/snapshot.lock" ] && [ "${MIFI_SNAPSHOT:-}" != yes ]; then exit 4; fi
    load
    IFS=' ' read -r stamp route mode pn dn || exit 2
    case "$route" in direct|proxy) ;; *) exit 2 ;; esac
    case "$mode" in auto|block|proxy) ;; *) exit 2 ;; esac
    for count in "$pn" "$dn"; do
        case "$count" in ''|*[!0-9]*|??????*|0?*) exit 2 ;; esac
        [ "$count" -le 32768 ] || exit 2
    done
    current=$(list_revision) || exit 7
    [ "$stamp" = "$current" ] || exit 5
    [ -f "$base/settings.conf" ] && [ ! -L "$base/settings.conf" ] || exit 7
    edit=$(mktemp -d "$base/.rules.XXXXXX") || exit 1
    mkdir "$edit/old" || exit 1
    for file in settings.conf proxy.txt direct.txt; do
        cp "$base/$file" "$edit/old/$file" || exit 1
    done
    # Receive the entire stream first. A broken connection cannot truncate a list.
    cat >"$edit/bytes" || exit 1
    [ "$(wc -c <"$edit/bytes")" = "$((pn+dn))" ] || exit 2
    dd if="$edit/bytes" of="$edit/proxy.txt" bs=1 count="$pn" 2>/dev/null &&
        dd if="$edit/bytes" of="$edit/direct.txt" bs=1 skip="$pn" 2>/dev/null || exit 1
    [ "$(wc -c <"$edit/proxy.txt")" = "$pn" ] && [ "$(wc -c <"$edit/direct.txt")" = "$dn" ] || exit 1
    rm "$edit/bytes" || exit 1
    # Only validated enum values are written into the shell configuration.
    # Require the standard single-assignment format to avoid editing custom code.
    awk -v d="$route" -v v="$mode" '
        /^DEFAULT=/ { print "DEFAULT=\047" d "\047"; a++; next }
        /^IPV6=/ { print "IPV6=\047" v "\047"; b++; next }
        { print }
        END { if (a!=1 || b!=1) exit 1 }
    ' "$base/settings.conf" >"$edit/settings.conf" || exit 7
    ln -s "$base/$engine.gz" "$edit/$engine.gz" || exit 1
    if gfw_mode "$edit/proxy.txt"; then
        [ -f "$base/gfw.db" ] && [ ! -L "$base/gfw.db" ] || exit 2
        ln "$base/gfw.db" "$edit/gfw.db" || cp "$base/gfw.db" "$edit/gfw.db" || exit 1
        for file in gfw.sh mifiweb.gz; do ln -s "$base/$file" "$edit/$file" || exit 1; done
    fi
    (base=$edit; load; [ "$DEFAULT" = "$route" ] && [ "$IPV6" = "$mode" ] || exit 1
     check_lists) >/dev/null 2>&1 || exit 2
    (base=$edit; check) >/dev/null 2>&1 || exit 1
    for file in settings.conf proxy.txt direct.txt; do
        cmp -s "$base/$file" "$edit/old/$file" || exit 5
    done
    was_running=no
    running && was_running=yes
    editing=yes
    for file in settings.conf proxy.txt direct.txt; do
        mv -f "$edit/$file" "$base/$file" || exit 1
    done
    if [ "$was_running" = yes ]; then
        restarting=yes
        (restart) >/dev/null 2>&1 || exit 1
    fi
    editing=no
    exit 0
}

# Reuse the installed client for a same-engine node change. The browser
# supplies only a link, never shell assignments or a configuration path.
panel_link() {
    mkdir "$run.install" 2>/dev/null || exit 4
    editing=no restarting=no edit='' changed_files=settings.conf
    trap finish_edit EXIT
    trap 'exit 1' HUP INT TERM
    if [ -d "$run/snapshot.lock" ] && [ "${MIFI_SNAPSHOT:-}" != yes ]; then exit 4; fi
    load
    was_running=no
    running && was_running=yes
    if [ -n "${MIFI_REQUIRE_PID:-}" ]; then
        [ "$was_running" = yes ] && [ "$MIFI_REQUIRE_PID" = "$(pid_of main)" ] || exit 5
    fi
    edit=$(mktemp -d "$base/.rules.XXXXXX") || exit 1
    mkdir "$edit/old" && cp "$base/settings.conf" "$edit/old/settings.conf" || exit 1
    sh "$base/update.sh" --parse >"$edit/node" || exit 2
    awk -F= '
        NR==FNR { replace[$1]=$0; next }
        $1 in replace { if (!seen[$1]++) print replace[$1]; next }
        { print }
        END { for (k in replace) if (!seen[k]) print replace[k] }
    ' "$edit/node" "$base/settings.conf" >"$edit/settings.conf" || exit 1
    (expected=$engine; base=$edit; load; [ "$engine" = "$expected" ]) || exit 2
    check_lists
    cmp -s "$edit/old/settings.conf" "$base/settings.conf" || exit 5
    editing=yes
    mv -f "$edit/settings.conf" "$base/settings.conf" || exit 1
    if [ "$was_running" = yes ]; then
        restarting=yes
        (restart) >/dev/null 2>&1 || exit 1
    elif [ "${MIFI_SNAPSHOT:-}" != yes ]; then
        (start) >/dev/null 2>&1 || exit 1
    fi
    editing=no
    exit 0
}

case "$2" in
    gfw) . "$base/gfw.sh"; gfw_update ;;
    link) panel_link ;;
    status) panel_status ;;
    rules) panel_rules ;;
    save) panel_save ;;
    *) exit 2 ;;
esac
