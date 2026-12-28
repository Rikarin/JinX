#!/usr/bin/env bash
# The shell's parts of the desktop: what lies above what, the room a bar takes,
# who has the keyboard, and screens that come and go.
# usage: layers.sh <program> <client>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here")
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/common.sh"
client=$2
# <name> <arguments...>: a part, once it is shown.
part() {
    local name=$1
    shift
    "$client" part "$@" > "$work/said-$name" 2>&1 &
    wait_for "grep -q '^size' '$work/said-$name'"
}
said() { diff - "$work/said-$1" || fail "$1 heard something else"; }
# <x> <y> <color>
shows() { shot now; [ "$(pixel now "$1" "$2")" = "$3" ]; }
hides() { ! shows "$@"; }

# A wallpaper behind everything, under the bar's room as well.
part wallpaper 0 15 0 0 -1 0 -1 204060
wait_for 'shows 0 0 204060'
wait_for 'shows 1279 719 204060'
foot --app-id=one --window-size-pixels=500x300 -o key-bindings.maximize=Control+m -o colors.background=000000 sh -c "read line; echo \"\$line\" > $work/one" 2> "$work/said-one" &
wait_for 'grep -q "^window one" "$log"'
grep -q '^window one .* at 48$' "$log" || fail 'the window is not where the first one goes'
wait_for 'shows 300 200 000000'
# A bar: a window that is there stays, one that fills the screen makes room.
wtype -M ctrl m -m ctrl
wait_for 'grep -q "^window one zoomed" "$log"'
# foot draws a title bar of its own, of another color.
wait_for 'hides 0 0 204060'
part bar 2 13 0 30 30 0 -1 c0c0c0
wait_for 'shows 640 29 c0c0c0'
wait_for 'hides 640 31 204060'
wait_for 'shows 1270 700 000000'
part dock 2 2 400 60 70 0 -1 a0a000
wait_for 'shows 640 700 a0a000'
wait_for 'shows 100 700 204060'
wait_for 'shows 100 640 000000'
said wallpaper <<< 'size 1280x720'
said bar <<< 'size 1280x30'
said dock <<< 'size 400x60'

# What asks for the keyboard for itself has it, and gives it back.
"$client" part 3 0 200 100 0 1 -1 ff00ff > "$work/said-search" 2>&1 & search=$!
wait_for 'shows 640 360 ff00ff'
# The seat has a keyboard while wtype runs.
wtype 'searched' -k Return
wait_for 'grep -q "^keyboard" "$work/said-search"'
kill -KILL "$search"
wait_for 'shows 640 360 000000'
wtype 'typed' -k Return
wait_for 'grep -q "^window closed, 0 left" "$log"'
[ "$(cat "$work/one")" = typed ] || fail "the window got '$(cat "$work/one")'"

# Another screen: the shell puts a part on it, a window is brought back from it.
kill -USR1 "$compositor"
wait_for '[ "$(grep -c "^output" "$log")" = 2 ]'
part second 0 15 0 0 -1 0 1 406020
said second <<< 'size 640x480'
kill -USR2 "$compositor"
wait_for 'grep -q "^closed" "$work/said-second"'
grep -q '^output .* gone' "$log" || fail 'the screen is not gone'
wait_for 'shows 0 100 204060'
if grep -q closed "$work/said-wallpaper"; then fail 'the part of the other screen was closed as well'; fi
stop
echo 'layers: a wallpaper, a bar and a dock, the room they take, the keyboard, and a second screen'
