#!/usr/bin/env bash
# The keys with a speaker or a sun on them are the shell's: no window hears of them, and the shell
# is told as each goes down and up, also while the screen is locked.
# usage: machine-keys.sh <program> <client>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here")
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/common.sh"
client=$2
mkdir "$work/pictures"
"$client" captures "$work/pictures" > "$work/said-shell" 2>&1 &
says() { wait_for "grep -qx '$1' '$work/said-shell'"; }
says ready
wtype -k XF86AudioRaiseVolume
says 'key 1 down'
says 'key 1 up'
wtype -M shift -M alt -k XF86AudioLowerVolume -m alt -m shift
says 'key 2 down fine'
wtype -M shift -k XF86AudioMute -m shift
says 'key 3 down'
wtype -k XF86AudioMicMute -k XF86AudioPlay -k XF86AudioNext -k XF86AudioPrev
for key in 4 5 6 7; do says "key $key down"; says "key $key up"; done
wtype -k XF86MonBrightnessUp -k XF86MonBrightnessDown
for key in 8 9; do says "key $key down"; says "key $key up"; done
# Any other is no such key.
wtype a
[ "$(grep -c '^key' "$work/said-shell")" = 18 ] || fail 'something else was a key of the machine'
stop
echo 'machine-keys: the shell hears of them, and nobody else'
