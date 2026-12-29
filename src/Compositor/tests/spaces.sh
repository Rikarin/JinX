#!/usr/bin/env bash
# A window that has the whole screen has a space of its own there, over the bar
# and the dock, which come as the pointer is at the edge.
# usage: spaces.sh <program> <client>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here")
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/common.sh"
client=$2
full() { wtype -M logo -M ctrl f -m ctrl -m logo; }
beside() { wtype -M ctrl -k "$1" -m ctrl; }

part wallpaper 0 15 0 0 -1 0 -1 204060
part bar 2 13 0 30 30 0 -1 c0c0c0
part dock 2 14 0 70 70 0 -1 a0a000
"$client" pointer 640,400
foot --app-id=other --window-size-pixels=500x300 -o colors.background=000000 sh -c "read line; echo \"\$line\" > $work/other" 2> "$work/said-other" &
wait_for 'grep -q "^window other" "$log"'
# Nothing to go to: the key is the application's.
beside Left
red one one
full
last 'window one full-screen'
drawn one 1280x720
# To the very corners, and over all else.
wait_for 'shows 0 0 ff0000'
wait_for 'shows 1279 719 ff0000'

"$client" pointer 640,0
last 'part bar revealed'
wait_for 'shows 640 10 c0c0c0'
"$client" pointer 640,20 640,25
shows 640 10 c0c0c0 || fail 'the bar goes with the pointer on it'
"$client" pointer 640,300
last 'part bar covered'
wait_for 'shows 640 10 ff0000'
"$client" pointer 640,719
last 'part dock revealed'
wait_for 'shows 640 700 a0a000'
"$client" pointer 640,300
last 'part dock covered'

# To the space of the desktop and back. What is typed goes to what is seen.
beside Left
last 'space 0 of 1'
wait_for 'shows 640 10 c0c0c0'
wait_for 'shows 200 250 000000'
beside Left
last 'space 0 of 1'
beside Right
last 'space 1 of 1'
wait_for 'shows 640 10 ff0000'
wtype -M logo -k Tab -m logo
wait_for 'shows 640 10 c0c0c0'
wtype 'typed' -k Return
wait_for '[ -s "$work/other" ]'
# After the key that was the application's.
[ "$(cat "$work/other")" = $'\e[1;5Dtyped' ] || fail "the other window got '$(cat "$work/other")'"
# The last window of the desktop's space is gone, and it is still what is seen.
wait_for 'shows 200 250 204060'
beside Right
wait_for 'shows 640 10 ff0000'

# Its own button takes it back, and makes it that large; with Option it is for
# its client, which is asked to zoom.
"$client" pointer 54,14 down up
last 'window one back in its place'
drawn one 300x200
wait_for 'shows 640 10 c0c0c0'
at=$(sed -n 's/^window one .* at //p' "$log")
"$client" pointer $((at + 54)),$((at + 44)) down up
last 'window one full-screen'
full
last 'window one back in its place'
wait_for 'shows 640 10 c0c0c0'
# Zoomed by a key, after which Option is still held.
wtype -M ctrl -M alt -k Up -m ctrl -s 60000 & held=$!
last 'window one zoomed'
"$client" pointer 54,44 down up
wait_for 'grep -qx "activated 2" "$work/said-one"'
kill "$held"

# One that goes while it has the screen leaves the desktop's.
red two two
full
drawn two 1280x720
wait_for 'shows 0 0 ff0000'
"$client" pointer 14,14 down up
wait_for 'shows 640 10 c0c0c0'
stop
echo 'spaces: a whole screen for one window, beside the desktop'
