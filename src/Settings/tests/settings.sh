#!/usr/bin/env bash
# The desktop is dark until told otherwise, says so to who asks the portal, tells
# of a change, and remembers it; and any setting is listed, read and written from
# the command line.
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
desktop=io.jinx.Desktop
"$program" write $desktop appearance light 2> "$work/said-none" && fail 'changed with no session'
"$program" nonsense 2> "$work/said-usage" && fail 'nonsense was taken'
grep -q '^usage' "$work/said-usage" || fail 'no usage'
dbus-daemon --session --nofork --nopidfile --address="unix:path=$work/bus" 2> "$work/said-bus" &
wait_for '[ -S "$work/bus" ]'
export DBUS_SESSION_BUS_ADDRESS=unix:path=$work/bus
ask() {
    dbus-send --session --print-reply=literal --dest=org.freedesktop.portal.Desktop \
        /org/freedesktop/portal/desktop "org.freedesktop.portal.Settings.$1" "${@:2}" 2>&1 | tr -s ' \n' ' '
}
scheme() { ask ReadOne string:org.freedesktop.appearance string:color-scheme; }

mkdir "$work/state" "$work/everyone"
serve() {
    JINX_SETTINGS_EVERYONE=$work/everyone/all.json STATE_DIRECTORY=$work/state "$program" > "$work/said-$1" 2>&1 & served=$!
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
"$program" write $desktop appearance light || fail 'light was refused'
[[ "$(scheme)" == *'uint32 2'* ]] || fail 'it did not change'
wait_for 'grep -q "uint32 2" "$work/said-monitor"'
"$program" write $desktop appearance pink 2> "$work/said-pink" && fail 'pink was taken'
grep -q 'dark, light' "$work/said-pink" || fail 'it does not say what may be'
"$program" write $desktop other 1 2> /dev/null && fail 'a setting there is not'
"$program" read io.jinx.Nobody a 2> /dev/null && fail 'a domain there is not'
said=$(dbus-send --session --print-reply=literal --dest=org.freedesktop.portal.Desktop /org/freedesktop/portal/desktop org.freedesktop.DBus.Introspectable.Introspect)
for name in org.freedesktop.portal.Settings org.freedesktop.portal.FileChooser; do
    [[ "$said" == *"<interface name=\"$name\">"* ]] || fail "it does not say that it has $name"
done
# Only one answers at a time.
"$program" > "$work/said-second" && fail 'two of them'
kill "$served"; wait "$served" || true
serve again
[[ "$(scheme)" == *'uint32 2'* ]] || fail 'it forgot'
[[ "$("$program" list)" == "$desktop"$'\nio.jinx.Notifications\nio.jinx.Shell' ]] || fail "the domains: $("$program" list)"
[[ "$("$program" list $desktop)" == 'appearance = "light" (chosen)'*': dark, light'* ]] || fail "the list: $("$program" list $desktop)"
"$program" reset $desktop || fail 'not forgotten'
[[ "$("$program" read $desktop appearance)" == dark ]] || fail 'it is not the standard one'

# For everyone, which the service hears of itself; and the user's own goes over it.
if [ "$(id -u)" = 0 ]; then
    export JINX_SETTINGS_EVERYONE=$work/everyone/all.json
    "$program" write --everyone $desktop appearance pink 2> /dev/null && fail 'pink for everyone'
    "$program" write --everyone $desktop appearance light || fail 'not for everyone'
    wait_for '[[ "$(scheme)" == *"uint32 2"* ]]'
    [[ "$("$program" list $desktop)" == *'(for everyone)'* ]] || fail 'who said it'
    "$program" write $desktop appearance dark
    [[ "$(scheme)" == *'uint32 1'* ]] || fail 'the user does not go over it'
    "$program" reset --everyone $desktop
    "$program" reset $desktop
    wait_for '[[ "$("$program" list $desktop)" != *"("* ]]'
fi

# What is kept may be broken.
"$program" write $desktop appearance light
kill "$served"; wait "$served" || true
echo gibberish > "$work/state/settings.db"
serve broken
[[ "$(scheme)" == *'uint32 1'* ]] || fail 'gibberish is a color scheme'
[ -f "$work/state/settings.db.broken" ] || fail 'what was broken is gone'
echo 'settings: dark at first, changed, told of and remembered, and any of them from the command line'
