#!/usr/bin/env bash
# What an application that is closed in may do with sound: it plays; it records only where
# it has the microphone; and it gets at what others play or do in no way that it tries.
# usage: closed.sh
set -euo pipefail
work=$(mktemp -d)
trap 'kill $(jobs -p) 2> /dev/null || true; wait; rm -rf "$work"' EXIT
fail() { echo "closed.sh: $1" >&2; tail -n 20 "$work"/said-* >&2; exit 1; }
wait_for() {
    for _ in $(seq 200); do
        if eval "$1"; then return; fi
        sleep 0.05
    done
    fail "waited 10 s for: $1"
}
export XDG_RUNTIME_DIR=$work XDG_STATE_HOME=$work/state XDG_CONFIG_HOME=$work/config HOME=$work PIPEWIRE_DEBUG=0
unset DBUS_SESSION_BUS_ADDRESS
mkdir -p "$work/config/pipewire/pipewire.conf.d"
cat > "$work/config/pipewire/pipewire.conf.d/devices.conf" <<X
context.objects = [
    { factory = adapter args = { factory.name = support.null-audio-sink node.name = speakers media.class = Audio/Sink audio.position = [ FL FR ] priority.session = 1000 } }
    { factory = adapter args = { factory.name = support.null-audio-sink node.name = microphone media.class = Audio/Source/Virtual audio.position = [ FL FR ] } }
]
X
dbus-daemon --session --nofork --nopidfile --address="unix:path=$work/bus" 2> "$work/said-bus" &
wait_for '[ -S "$work/bus" ]'
export DBUS_SESSION_BUS_ADDRESS=unix:path=$work/bus
mkdir -p "$work/jinx-sound/plays" "$work/jinx-sound/records"
pipewire > "$work/said-pipewire" 2>&1 &
wait_for '[ -S "$work/jinx-sound/records/pipewire-0" ]'
WIREPLUMBER_DEBUG=2 wireplumber > "$work/said-wireplumber" 2>&1 &
wait_for 'wpctl inspect @DEFAULT_AUDIO_SINK@ 2> /dev/null | grep -q speakers'
head -c 2000000 /dev/urandom > "$work/noise.raw"
plays=plays records=records
links() { pw-link -l 2> /dev/null || true; }
# <socket> <program> <argument>...: as an application would.
as() { local socket=$1; shift; PIPEWIRE_REMOTE=$work/jinx-sound/$socket/pipewire-0 timeout 20 "$@"; }
# <name> <argument>...: whether a stream of that name gets any sound from anywhere. The
# one after it did, so that it had the time.
heard() {
    local socket=$1 name=$2; shift 2
    as "$socket" pw-record -P "{ node.name = $name $* }" "$work/$name.wav" > "$work/said-$name" 2>&1 & local one=$!
    pw-record -P "{ node.name = after-$name }" "$work/after.wav" > /dev/null 2>&1 & local two=$!
    wait_for "links | grep -q 'after-$name:'"
    local all; all=$(links)
    kill "$one" "$two" 2> /dev/null || true
    wait "$one" "$two" 2> /dev/null || true
    [[ "$(grep -A1 "^$name:input" <<< "$all")" == *'|<-'* ]]
}

# It plays, with the right to the microphone and without.
for socket in $plays $records; do
    as $socket pw-play --raw -P "{ node.name = song-$socket }" "$work/noise.raw" > "$work/said-$socket" 2>&1 & song=$!
    wait_for "links | grep -q 'song-$socket:output'"
    [ $socket = $records ] || first=$song
done
heard $records wanted || fail 'one with the right does not record'
! heard $plays spied || fail 'one without the right records'
# What the speakers play is everyone's.
! heard $records speakers-too 'stream.capture.sink = true' || fail 'it records what others play'
! heard $plays speakers-only 'stream.capture.sink = true' || fail 'without the right it records what others play'
! heard $plays by-name 'target.object = microphone' || fail 'it records by the name of the microphone'
# No other speaker, which would hear everyone.
! heard $plays false-speaker 'media.class = Audio/Sink priority.session = 9000' || fail 'it is a speaker'
! heard $records false-speaker-2 'media.class = Audio/Sink priority.session = 9000' || fail 'with the right it is a speaker'
! heard $plays false-stream 'media.class = Stream/Output/Audio' || fail 'what calls itself one that plays records'
[[ "$(wpctl inspect @DEFAULT_AUDIO_SINK@)" == *'"speakers"'* ]] || fail 'another speaker is used'
# It sees no other program, and cannot say that it may.
for socket in $plays $records; do
    seen=$(as $socket pw-cli ls 2>&1 || true)
    [[ "$seen" != *'PipeWire:Interface:Client/'* && "$seen" != *song-* && "$seen" != *Metadata* ]] || fail "$socket sees: $seen"
done
speakers=$(pw-cli ls Node | grep -B9 '"speakers"' | sed -n 's/^\tid \([0-9]*\),.*/\1/p' | tail -n 1)
microphone=$(pw-cli ls Node | grep -B9 '"microphone"' | sed -n 's/^\tid \([0-9]*\),.*/\1/p' | tail -n 1)
as $plays pw-cli set-param "$speakers" Props '{ mute = true }' > "$work/said-mute" 2>&1 || true
[[ "$(wpctl get-volume @DEFAULT_AUDIO_SINK@)" != *MUTED* ]] || fail 'it muted the speakers'
as $plays pw-cli destroy "$speakers" > "$work/said-destroy" 2>&1 || true
as $plays pw-metadata -n default 0 default.configured.audio.sink '{ "name": "other" }' > "$work/said-metadata" 2>&1 || true
[[ "$(wpctl inspect @DEFAULT_AUDIO_SINK@)" == *'"speakers"'* ]] || fail 'the speakers are gone'
! [[ "$(as $plays pw-link speakers:monitor_FL microphone:input_FL 2>&1)" == '' ]] || fail 'it makes links'
echo 'closed.sh: ok'
