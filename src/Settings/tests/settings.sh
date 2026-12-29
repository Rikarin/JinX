#!/usr/bin/env bash
# The desktop is dark until told otherwise, says so to who asks the portal, tells
# of a change, and remembers it.
# usage: settings.sh <jinx-settings>
set -euo pipefail
program=$(realpath "$1")
work=$(mktemp -d)
trap 'kill $(jobs -p) 2> /dev/null || true; wait; rm -rf "$work"' EXIT
fail() { echo "settings.sh: $1" >&2; tail -n +1 "$work"/said-* >&2; exit 1; }
wait_for() {
    for _ in $(seq 200); do
        if eval "$1"; then return; fi
        sleep 0.05
    done
    fail "waited 10 s for: $1"
}

unset DBUS_SESSION_BUS_ADDRESS
export XDG_RUNTIME_DIR=$work
said=$("$program" light) && fail 'changed with no session'
[[ "$said" == 'not changed: '* ]] || fail "with no session it said: $said"
dbus-daemon --session --nofork --nopidfile --address="unix:path=$work/bus" 2> "$work/said-bus" &
wait_for '[ -S "$work/bus" ]'
export DBUS_SESSION_BUS_ADDRESS=unix:path=$work/bus
ask() {
    dbus-send --session --print-reply=literal --dest=org.freedesktop.portal.Desktop \
        /org/freedesktop/portal/desktop "org.freedesktop.portal.Settings.$1" "${@:2}" 2>&1 | tr -s ' \n' ' '
}
scheme() { ask ReadOne string:org.freedesktop.appearance string:color-scheme; }

mkdir "$work/state"
serve() {
    STATE_DIRECTORY=$work/state "$program" > "$work/said-$1" 2>&1 & served=$!
    wait_for "grep -q 'the desktop is' '$work/said-$1'"
    wait_for '[[ "$(scheme)" == *uint32* ]]'
}
serve first
[[ "$(scheme)" == *'uint32 1'* ]] || fail "it is not dark: $(scheme)"
[[ "$(ask Read string:org.freedesktop.appearance string:color-scheme)" == *'variant uint32 1'* ]] || fail 'the older way of asking'
for names in org.freedesktop.appearance 'org.freedesktop.*' '' org.other,org.freedesktop.appearance; do
    [[ "$(ask ReadAll "array:string:$names")" == *appearance*color-scheme*'uint32 1'* ]] || fail "all of '$names': $(ask ReadAll "array:string:$names")"
done
[[ "$(ask ReadAll array:string:org.other)" != *color-scheme* ]] || fail 'told what was not asked for'
[[ "$(ask ReadOne string:org.other string:color-scheme)" == *NotFound* ]] || fail 'knows of what there is not'
[[ "$(ask Other)" == *UnknownMethod* ]] || fail 'answers to anything'

dbus-monitor --session "type='signal',member='SettingChanged'" > "$work/said-monitor" 2>&1 &
wait_for 'grep -q NameLost "$work/said-monitor" || grep -q NameAcquired "$work/said-monitor"'
"$program" light || fail 'light was refused'
[[ "$(scheme)" == *'uint32 2'* ]] || fail 'it did not change'
wait_for 'grep -q "uint32 2" "$work/said-monitor"'
"$program" pink > /dev/null && fail 'pink was taken'
said=$(dbus-send --session --print-reply --dest=org.freedesktop.portal.Desktop /org/freedesktop/portal/desktop io.jinx.Settings1.SetColorScheme uint32:7 2>&1) && fail "a scheme there is not: $said"
[[ "$said" == *InvalidArgs* ]] || fail "a scheme there is not: $said"
said=$(dbus-send --session --print-reply=literal --dest=org.freedesktop.portal.Desktop /org/freedesktop/portal/desktop org.freedesktop.DBus.Introspectable.Introspect)
for name in org.freedesktop.portal.Settings org.freedesktop.portal.FileChooser io.jinx.Settings1; do
    [[ "$said" == *"<interface name=\"$name\">"* ]] || fail "it does not say that it has $name"
done
# Only one answers at a time.
"$program" > "$work/said-second" && fail 'two of them'
kill "$served"; wait "$served" || true
serve again
[[ "$(scheme)" == *'uint32 2'* ]] || fail 'it forgot'
# What is kept may be broken.
kill "$served"; wait "$served" || true
echo gibberish > "$work/state/color-scheme"
serve broken
[[ "$(scheme)" == *'uint32 1'* ]] || fail 'gibberish is a color scheme'
echo 'settings: dark at first, changed, told of and remembered'
