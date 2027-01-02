#!/usr/bin/env bash
# What the computer is used by: its display and keys are made brighter by their keys and in
# the control center, another layout is there at once and in the menu bar, the evening's
# light comes, a battery that runs down is told of, and a computer that is left sleeps.
# usage: devices.sh <compositor> <shell> <folder of pictures> <jinx-settings> <compositor's test client>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here")
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/../../Compositor/tests/common.sh"
settings=$4 client=$5 tests=$(realpath "$(dirname "$0")")
says() { wait_for "grep -q '$2' '$work/said-$1'"; }
press() { "$client" pointer "$1" down up 640,500; }
set_to() { "$settings" write io.jinx.Shell "$@"; }
picture() { [ -z "${PICTURES:-}" ] || { sleep 0.5; grim "$PICTURES/$1.png"; }; }
export HOME=$work/home
mkdir -p "$HOME" "$work/state" "$work/power" "$work"/class/{backlight/screen,leds/a::kbd_backlight,power_supply/BAT0}
give() { echo "$2" > "$work/class/$1"; }
give backlight/screen/type firmware
give backlight/screen/max_brightness 1000
give backlight/screen/brightness 1000
give leds/a::kbd_backlight/max_brightness 4
give leds/a::kbd_backlight/brightness 0
give power_supply/BAT0/type Battery
give power_supply/BAT0/status Charging
give power_supply/BAT0/capacity 9
unset DBUS_SESSION_BUS_ADDRESS
dbus-daemon --session --nofork --nopidfile --address="unix:path=$XDG_RUNTIME_DIR/bus" > "$work/said-bus" 2>&1 &
# One that lets everyone take the names of the system's services.
dbus-daemon --session --nofork --nopidfile --address="unix:path=$work/system" > "$work/said-system" 2>&1 &
export DBUS_SYSTEM_BUS_ADDRESS=unix:path=$work/system
wait_for '[ -S "$XDG_RUNTIME_DIR/bus" ] && [ -S "$work/system" ]'
DBUS_SESSION_BUS_ADDRESS=$DBUS_SYSTEM_BUS_ADDRESS "$tests/lights.py" "$work/class" > "$work/said-lights" 2>&1 &
says lights '^there'
python3 - "$work/power/suspend" > "$work/said-power" 2>&1 <<'P' &
import socket, sys
listener = socket.socket(socket.AF_UNIX)
listener.bind(sys.argv[1])
listener.listen()
while True:
    listener.accept()
    print('sleeps', flush=True)
P
STATE_DIRECTORY=$work/state "$settings" > "$work/said-settings" 2>&1 &
wait_for '"$settings" write io.jinx.Desktop appearance "${SHADE:-light}" > "$work/said-first" 2>&1'
STATE_DIRECTORY=$work/state "$2" --pictures "$3" --wallpaper harbor --time 12:00 --machine "$work/class" --power "$work/power" > "$work/said-shell" 2>&1 &
says shell '^bar on'
says shell '^displays: HEADLESS-1 1280x720+0+0$'
says shell '^keyboard us$'

# The display that is the computer's own is the one with the light.
wtype -k XF86KbdBrightnessUp
says shell '^Keyboard: 25$'
says lights '^light leds a::kbd_backlight 1$'
wtype -k XF86MonBrightnessDown
says shell '^Display: 94$'
says lights '^light backlight screen 880$'
picture key
press 1120,14
says shell '^control center on'
picture controls
press 1100,218
wait_for "[ \"\$(grep -c '^light backlight' '$work/said-lights')\" -ge 2 ]"
press 1120,14
says shell '^control center closed'
press 1260,14
says shell '^notification center on'
press 1260,14
says shell '^notification center closed'

# A second layout has an item in the menu bar, by which it is chosen.
piece() { grim -g "$1" -t ppm - | sha256sum; }
sign=$(piece '1084,4 20x20') below=$(piece '1100,60 60x40')
set_to keyboard.layouts us de
says shell '^keyboard us de$'
wait_for '[ "$(piece "1084,4 20x20")" != "$sign" ]'
picture layouts
press 1094,14
wait_for '[ "$(piece "1100,60 60x40")" != "$below" ]'
picture layout-menu
press 1130,71
says shell '^layout 1$'
set_to keyboard.layouts us
says shell '^keyboard us$'

# The evening.
set_to night.on true
says shell '^night light 50$'
set_to night.warmth 80
says shell '^night light 80$'
set_to night.on false
says shell '^night light 0$'

# Pulled out with little in it.
give power_supply/BAT0/status Discharging
says shell '^on its battery'
says shell '^the battery is nearly empty'
says shell '^notification 1 of io.jinx.SystemSettings'
[ "$(grep -c '^control center on' "$work/said-shell")" = 1 ] || fail 'the sign opened what it closed'
[ -z "${PICTURES:-}" ] || sleep 2
picture battery
stop
echo 'devices: lights by key, layouts, the night, a low battery'
