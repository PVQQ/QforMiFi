#!/bin/sh
# Fixed operations only. No general command runner or file path arguments.
set -eu
umask 077
base=${MIFI_BASE:-/data/qformifi}
case "$1" in
    status|rules|save|gfw) exec "$base/qformifi" panel "$1" ;;
    start|stop|restart|update) exec "$base/qformifi" "$1" ;;
    tick)
        sh "$base/insights.sh" tick >/dev/null
        exec sh "$base/nodes.sh" failover ;;
    stats|diagnose|logs) exec sh "$base/insights.sh" "$1" ;;
    nodes) exec sh "$base/nodes.sh" list ;;
    node|put|remove|ping|auto|use) exec sh "$base/nodes.sh" "$1" ;;
    switch)
        sh "$base/nodes.sh" list </dev/null >/dev/null
        exec sh "$base/update.sh" --node ;;
    backup) exec sh "$base/snapshot.sh" export ;;
    restore) exec sh "$base/snapshot.sh" restore ;;
    *) exit 2 ;;
esac
