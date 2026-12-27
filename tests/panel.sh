#!/bin/sh
# Exercise the device-side file transaction with no privileges or real proxy.
set -e
cd "$(dirname "$0")/.."
temp=$(mktemp -d)
trap 'rm -rf "${temp:?}"' EXIT
base=$temp/profile run=$temp/run
mkdir "$base" "$run"
cp qformifi/settings.conf qformifi/proxy.txt qformifi/direct.txt "$base"
cp -R "$base" "$temp/before"
# shellcheck disable=SC1090,SC1091
load() { . "$base/settings.conf"; engine=sslocal; }
unlock() { :; }
check() { :; }
check_lists() { :; }
gfw_mode() { return 1; }
running() { [ "$scenario" != stopped ]; }
restart() {
    echo restart >>"$temp/actions"
    if [ "$scenario" != saved ]; then
        [ "$(wc -l <"$temp/actions")" -eq 2 ] || return 1
        # A restored supervisor must be able to receive TERM later.
        sh -c 'trap "exit 0" TERM; kill -TERM $$; exit 1' || return 1
        diff -r "$temp/before" "$base" | grep -v '^Only in .*: .rules\.' >"$temp/diff" || :
        [ ! -s "$temp/diff" ] || return 1
        [ "$scenario" != broken ] || return 1
    fi
}
panel() {
    set -- panel "$1"
    # shellcheck disable=SC1091
    . ./qformifi/panel.sh
}
scenario=failed
(panel rules) >"$temp/original"
stamp=$(awk 'NR==1 {print $1}' "$temp/original")
printf '%s proxy block 11 0\nexample.org' "$stamp" >"$temp/good"
printf '%s proxy block 11 0\nexample.or' "$stamp" >"$temp/short"
attempt() {
    : >"$temp/actions"
    rc=0
    (panel save) <"$temp/$1" || rc=$?
    [ "$rc" = "$2" ] && [ ! -e "$run.install" ] && [ "$(wc -l <"$temp/actions")" = "$3" ] ||
        { echo "$scenario: $rc, expected $2, $3 restarts"; exit 1; }
}
attempt short 2 0
attempt good 1 2
diff -r "$temp/before" "$base"
scenario=broken
attempt good 8 2
test -d "$base"/.rules.*/old
rm -rf "${base:?}"/.rules.*
scenario=stopped
attempt good 0 0
grep -Fxq "DEFAULT='proxy'" "$base/settings.conf"
grep -Fxq "IPV6='block'" "$base/settings.conf"
test ! -s "$base/direct.txt"
test "$(cat "$base/proxy.txt")" = example.org
attempt good 5 0
scenario=saved
cp "$temp/original" "$temp/restore"
(panel rules) >"$temp/changed"
stamp=$(awk 'NR==1 {print $1}' "$temp/changed")
sed -i "1s/^[^ ]*/$stamp/" "$temp/restore"
attempt restore 0 1
diff -r "$temp/before" "$base"
echo 'Panel rollback and concurrency checks passed'
