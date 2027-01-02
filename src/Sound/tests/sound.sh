#!/usr/bin/env bash
# The sound of a session, with PipeWire and WirePlumber as they are and devices that are
# made up: what there is, how loud it is, which one is used and that one comes and goes;
# and that a program plays and records through Platform, by a wire from the speakers into
# the microphone.
# usage: sound.sh <jinx-sound>
set -euo pipefail
program=$(realpath "$1")
work=$(mktemp -d)
trap 'kill $(jobs -p) 2> /dev/null || true; wait; rm -rf "$work"' EXIT
fail() { echo "sound.sh: $1" >&2; tail -n 20 "$work"/said-* >&2; exit 1; }
wait_for() {
    for _ in $(seq 200); do
        if eval "$1"; then return; fi
        sleep 0.05
    done
    fail "waited 10 s for: $1; $("$program" list 2>&1)"
}

export XDG_RUNTIME_DIR=$work XDG_STATE_HOME=$work/state XDG_CONFIG_HOME=$work/config HOME=$work PIPEWIRE_DEBUG=0
mkdir -p "$work/config/pipewire/pipewire.conf.d"
device() {
    echo "{ factory = adapter args = { factory.name = support.null-audio-sink node.name = \"$1\" node.description = \"$2\" media.class = $3 audio.position = [ $4 ] $5 } }"
}
cat > "$work/config/pipewire/pipewire.conf.d/devices.conf" <<X
context.objects = [
    $(device speakers 'Speakers' Audio/Sink 'FL FR' 'priority.session = 1100')
    $(device headphones 'Headphones & more' Audio/Sink 'FL FR' 'priority.session = 1000')
    $(device microphone 'Microphone' Audio/Source/Virtual MONO '')
]
X
dbus-daemon --session --nofork --nopidfile --address="unix:path=$work/bus" 2> "$work/said-bus" &
wait_for '[ -S "$work/bus" ]'
export DBUS_SESSION_BUS_ADDRESS=unix:path=$work/bus

# It waits for PipeWire, and nothing is made up meanwhile.
"$program" > "$work/said-sound" 2>&1 &
wait_for '"$program" list > /dev/null 2>&1'
[ -z "$("$program" list)" ] || fail "something is there before PipeWire is: $("$program" list)"
mkdir -p "$work/jinx-sound/plays" "$work/jinx-sound/records"
pipewire > "$work/said-pipewire" 2>&1 & pipewire=$!
wait_for '[ -S "$work/pipewire-0" ]'
wireplumber > "$work/said-wireplumber" 2>&1 & wireplumber=$!

# <title>: its line; <title> <column>: that of it.
line() { "$program" list | awk -F '\t' -v title="$1" '$5 == title'; }
of() { line "$1" | cut -f "$2"; }
wait_for '[ "$(of Speakers 3)" = used ]'
wait_for '[ "$(of Microphone 3)" = used ]'
[ "$(of Speakers 2) $(of Microphone 2) $(of "Headphones & more" 3)" = 'output input -' ] || fail 'which is which'

"$program" volume 40
wait_for '[ "$(of Speakers 4)" = 40 ]'
"$program" mute
wait_for '[ "$(of Speakers 4)" = "40 muted" ]'
"$program" unmute
"$program" volume 100
wait_for '[ "$(of Speakers 4)" = 100 ]'
"$program" volume 101 > /dev/null && fail 'louder than it can be'
"$program" volume 50 99999 > /dev/null && fail 'a device that is not there'
# Something that is no device, such as the sound system itself.
"$program" mute 0 > /dev/null && fail 'PipeWire was muted'

# What is played is heard, and only then.
pw-link speakers:monitor_FL microphone:input_MONO
heard=$("$program" listen) || fail "nothing is recorded: $heard"
[ "$heard" = 0 ] || fail "silence is $heard"
"$program" listen > "$work/said-heard" & listening=$!
wait_for '[ -n "$("$program" list | grep records)" ]'
"$program" play alert
wait "$listening"
[ "$(cat "$work/said-heard")" -gt 10 ] || fail "the alert is $(cat "$work/said-heard") loud"
"$program" play nonsense > /dev/null && fail 'a sound that is not there'

# The other one is used from now on, also after the sound system was away.
"$program" choose "$(of 'Headphones & more' 1)"
wait_for '[ "$(of "Headphones & more" 3)" = used ]'
[ "$(of Speakers 3)" = - ] || fail 'two are used'
sleep 1.5 # WirePlumber writes it down a second later.
kill "$wireplumber" "$pipewire"
wait "$wireplumber" "$pipewire" || true
wait_for '[ -z "$("$program" list)" ]'
pipewire > "$work/said-pipewire" 2>&1 &
wait_for '[ -S "$work/pipewire-0" ]'
wireplumber > "$work/said-wireplumber" 2>&1 &
wait_for '[ "$(of "Headphones & more" 3)" = used ]'

# One that goes is not missed: another is used.
pw-cli destroy "$(of 'Headphones & more' 1)" > /dev/null
wait_for '[ "$(of Speakers 3)" = used ]'
[ -z "$(line 'Headphones & more')" ] || fail 'it is still there'
echo 'sound.sh: ok'
