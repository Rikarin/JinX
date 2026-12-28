#!/usr/bin/env bash
# The bar is dark or light as the settings say, and changes with them.
# usage: dark.sh <compositor> <shell> <folder of pictures> <jinx-settings>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here")
# shellcheck source=src/compositor/tests/common.sh
. "$(dirname "$0")/../../compositor/tests/common.sh"
settings=$4
# How bright the bar is, where nothing is written.
bright() { local rgb; shot now; rgb=$(pixel now 640 14); echo $((16#${rgb:0:2} + 16#${rgb:2:2} + 16#${rgb:4:2})); }

unset DBUS_SESSION_BUS_ADDRESS
dbus-daemon --session --nofork --nopidfile --address="unix:path=$XDG_RUNTIME_DIR/bus" > "$work/said-bus" 2>&1 &
wait_for '[ -S "$XDG_RUNTIME_DIR/bus" ]'
"$settings" > "$work/said-settings" 2>&1 &
# Refused until there is one that answers.
wait_for '"$settings" dark > "$work/said-dark" 2>&1'
"$2" --pictures "$3" --wallpaper harbor --time 12:00 > "$work/said-shell" 2>&1 &
wait_for 'grep -q "^wallpaper harbor" "$work/said-shell"'
wait_for '[ "$(bright)" -lt 380 ]'
"$settings" light
wait_for '[ "$(bright)" -gt 500 ]'
"$settings" dark
wait_for '[ "$(bright)" -lt 380 ]'
stop
echo 'dark: as the settings say, at first and when they change'
