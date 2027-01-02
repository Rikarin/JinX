#!/usr/bin/env bash
# Wi-Fi in the control center: its sign turns it on, the networks unfold, and one that is
# open or known is joined. With the network's service as it is, and made-up networks.
# usage: wifi.sh <compositor> <shell> <folder of pictures> <jinx-settings> <compositor's test client> <jinx-network>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here")
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/../../Compositor/tests/common.sh"
settings=$4 client=$5 network=$(realpath "$6") tests=$(realpath "$(dirname "$0")")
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
"$tests/../../Network/tests/radio.py" > "$work/said-radio" 2>&1 &
says radio '^there'
"$network" > "$work/said-network" 2>&1 &
wait_for '"$network" list | grep -q "^enp0s1.wired.online"'
"$settings" > "$work/said-settings" 2>&1 &
wait_for '"$settings" write io.jinx.Desktop appearance "${SHADE:-light}" > "$work/said-first" 2>&1'
STATE_DIRECTORY=$work/state "$2" --pictures "$3" --wallpaper harbor --time 12:00 > "$work/said-shell" 2>&1 &
says shell '^bar on'
press 1120,14
says shell '^control center on'
picture() { [ -z "${PICTURES:-}" ] || { sleep 0.5; grim "$PICTURES/$1.png"; }; }
# The blue left of its sign.
hides 977 76 0071e3 || fail 'it is on already'
press 989,76
says radio '^on'
wait_for 'shows 977 76 0071e3'
press 1237,76
picture networks
# The first is known, and joined with no question.
press 1100,123
says radio '^joined Home'
wait_for '"$network" list | grep -q "^joined.*Home"'
picture joined
press 1100,123
says radio '^left'
# The café's, which is open, is the second now.
press 1100,151
says radio '^joined Harbor'
press 989,76
says radio '^off'
wait_for 'hides 977 76 0071e3'
stop
echo 'wifi: on, a known network and an open one, left and off'
