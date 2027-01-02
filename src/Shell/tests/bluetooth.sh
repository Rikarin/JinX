#!/usr/bin/env bash
# Bluetooth in the control center: its sign turns it off and on, the paired devices unfold,
# and one is connected, whose battery is nearly empty. With the service as it is, and
# made-up devices.
# usage: bluetooth.sh <compositor> <shell> <folder of pictures> <jinx-settings> <compositor's test client> <jinx-bluetooth>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here")
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/../../Compositor/tests/common.sh"
settings=$4 client=$5 bluetooth=$(realpath "$6") tests=$(realpath "$(dirname "$0")")
says() { wait_for "grep -q '$2' '$work/said-$1'"; }
press() { "$client" pointer "$1" down up 640,500; }
export HOME=$work/home
mkdir -p "$HOME" "$work/state"
unset DBUS_SESSION_BUS_ADDRESS
dbus-daemon --session --nofork --nopidfile --address="unix:path=$XDG_RUNTIME_DIR/bus" > "$work/said-bus" 2>&1 &
# One that lets everyone take the names of the system's services.
dbus-daemon --session --nofork --nopidfile --address="unix:path=$work/system" > "$work/said-system" 2>&1 &
export DBUS_SYSTEM_BUS_ADDRESS=unix:path=$work/system
wait_for '[ -S "$XDG_RUNTIME_DIR/bus" ] && [ -S "$work/system" ]'
"$tests/../../Bluetooth/tests/radio.py" > "$work/said-radio" 2>&1 &
says radio '^there'
mkdir -p "$work/kept"
STATE_DIRECTORY=$work/kept "$bluetooth" > "$work/said-bluetooth" 2>&1 &
says radio '^on'
wait_for '"$bluetooth" list | grep -q "^bluetooth.on"'
"$settings" > "$work/said-settings" 2>&1 &
wait_for '"$settings" write io.jinx.Desktop appearance "${SHADE:-light}" > "$work/said-first" 2>&1'
STATE_DIRECTORY=$work/state "$2" --pictures "$3" --wallpaper harbor --time 12:00 > "$work/said-shell" 2>&1 &
says shell '^bar on'
press 1120,14
says shell '^control center on'
picture() { [ -z "${PICTURES:-}" ] || { sleep 0.5; grim "$PICTURES/$1.png"; }; }
# The blue left of its sign.
wait_for 'shows 977 76 0071e3'
press 989,76
says radio '^off'
wait_for 'hides 977 76 0071e3'
[ -e "$work/kept/off" ] || fail 'it would be on again after a restart'
press 989,76
wait_for 'shows 977 76 0071e3'
[ ! -e "$work/kept/off" ] || fail 'it would be off again after a restart'
press 1237,76
picture devices
# The headphones are the first. That their battery is nearly empty is said above the
# switch, so nothing is pressed there from here on.
press 1100,123
says radio '^connected Headphones'
says shell 'battery is nearly empty: headphones'
press 1100,151
says radio '^connected Keyboard'
wait_for '[ "$("$bluetooth" list | grep -c "connected")" = 2 ]'
picture connected
press 1100,151
says radio '^left Keyboard'
stop
echo 'bluetooth: off and on, two devices connected, and a battery that is nearly empty'
