#!/usr/bin/env bash
# The keys for the sound change how loud it is, one step each and more while one is down,
# and show it; the control center does and follows the same, and has the sound go
# elsewhere. With PipeWire as it is, and devices that are made up.
# usage: sound.sh <compositor> <shell> <folder of pictures> <jinx-settings> <compositor's test client> <jinx-sound>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here")
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/../../Compositor/tests/common.sh"
settings=$4 client=$5 sound=$(realpath "$6")
says() { wait_for "grep -q '$2' '$work/said-$1'"; }
press() { "$client" pointer "$1" down up 640,500; }
is() { wait_for "shows $1 $2 $3"; }
export HOME=$work/home XDG_CONFIG_HOME=$work/config XDG_STATE_HOME=$work/state PIPEWIRE_DEBUG=0
mkdir -p "$HOME" "$work/state" "$work/config/pipewire/pipewire.conf.d"
cat > "$work/config/pipewire/pipewire.conf.d/devices.conf" <<X
context.objects = [
    { factory = adapter args = { factory.name = support.null-audio-sink node.name = speakers node.description = "Speakers" media.class = Audio/Sink audio.position = [ FL FR ] priority.session = 1100 } }
    { factory = adapter args = { factory.name = support.null-audio-sink node.name = headphones node.description = "Headphones" media.class = Audio/Sink audio.position = [ FL FR ] priority.session = 1000 } }
]
X
unset DBUS_SESSION_BUS_ADDRESS
dbus-daemon --session --nofork --nopidfile --address="unix:path=$XDG_RUNTIME_DIR/bus" > "$work/said-bus" 2>&1 &
wait_for '[ -S "$XDG_RUNTIME_DIR/bus" ]'
"$settings" > "$work/said-settings" 2>&1 &
wait_for '"$settings" write io.jinx.Desktop appearance "${SHADE:-light}" > "$work/said-first" 2>&1'
mkdir -p "$XDG_RUNTIME_DIR/jinx-sound/plays" "$XDG_RUNTIME_DIR/jinx-sound/records"
pipewire > "$work/said-pipewire" 2>&1 &
wait_for '[ -S "$XDG_RUNTIME_DIR/pipewire-0" ]'
wireplumber > "$work/said-wireplumber" 2>&1 &
"$sound" > "$work/said-sound" 2>&1 &
of() { "$sound" list | awk -F '\t' -v title="$1" '$5 == title' | cut -f "$2"; }
wait_for '[ "$(of Speakers 3)" = used ]'
"$sound" volume 50
wait_for '[ "$(of Speakers 4)" = 50 ]'
STATE_DIRECTORY=$work/state "$2" --pictures "$3" --wallpaper harbor --time 12:00 > "$work/said-shell" 2>&1 &
says shell '^bar on'

says shell '^sound is heard from Speakers'

# A sixteenth more, and that is shown until a moment later.
wtype -k XF86AudioMute
says shell '^Speakers: 0'
wait_for '[ "$(of Speakers 4)" = "50 muted" ]'
wtype -k XF86AudioRaiseVolume
says shell '^Speakers: 56'
wait_for '[ "$(of Speakers 4)" = 56 ]'
[ -z "${PICTURES:-}" ] || { sleep 0.3; grim "$PICTURES/level.png"; }
wtype -k XF86AudioLowerVolume -k XF86AudioLowerVolume
says shell '^Speakers: 44'
# A quarter of a step.
wtype -M shift -M alt -k XF86AudioRaiseVolume -m alt -m shift
says shell '^Speakers: 45'
# For as long as it is down.
wtype -P XF86AudioLowerVolume -s 600000 & holding=$!
wait_for '[ "$(of Speakers 4)" = 0 ]'
kill "$holding"
wait "$holding" || true

# The control center has the same, and where it is heard.
press 1120,14
says shell '^control center on'
"$sound" volume 100
wait_for '[ "$(of Speakers 4)" = 100 ]'
[ -z "${PICTURES:-}" ] || { sleep 0.6; grim "$PICTURES/controls.png"; }
# Its middle is half, as near as a pixel is.
press 1126,228
wait_for 'volume=$(of Speakers 4); [ "$volume" -gt 45 ] && [ "$volume" -lt 55 ]'
press 1237,200
"$sound" list > "$work/said-list"
[ -z "${PICTURES:-}" ] || { sleep 0.6; grim "$PICTURES/outputs.png"; }
# The second of those that are listed below.
wait_for 'press 1100,290; [ "$(of Headphones 3)" = used ]'
says shell '^sound is heard from Headphones'
stop
echo 'sound: the keys and the control center do the real thing'
