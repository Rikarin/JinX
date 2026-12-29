#!/usr/bin/env bash
# From one application to another with Command-Tab, which the shell shows, and
# between the windows of one with Command-`.
# usage: switch.sh <program> <client>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here")
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/common.sh"
client=$2
heard() { wait_for "[ \"\$(tail -n $(wc -l <<< "$1") '$work/said-shell')\" = '$1' ]"; }
# <id>: which window is active.
active() { wait_for "[ \"\$(for id in 1 2 3 4; do grep \"^window \$id \" '$work/said-shell' | tail -n 1; done | grep ' state 1 ' | cut -d' ' -f2 | tr '\n' ' ')\" = '$1 ' ]"; }
"$client" windows > "$work/said-shell" 2>&1 &
red pair 1 1
red pair 2 2
red other 3 1
red third 4 1
active 4

# Both windows of the pair come to the front.
wtype -M logo -k Tab -k Tab -m logo
last 'application pair active'
active 2
grep -A3 '^can switch to third' "$work/said-shell" | head -n 4 | diff - <(printf 'can switch to third\ncan switch to other\ncan switch to pair\nswitches to 1 on HEADLESS-1\n') || fail 'other applications can be switched to'
"$client" ask activate 3
active 3
wtype -M logo -M shift -k Tab -m shift -m logo
last 'application third active'

# While it is held down: another by the arrows or the pointer, and none after
# Escape or without the keyboard.
wtype -M logo -k Tab -k Right -k Escape -m logo
heard 'switches to 1 on HEADLESS-1
switches to 2 on HEADLESS-1
switched'
active 4
wtype -M logo -k Tab -s 60000 & held=$!
heard 'switches to 1 on HEADLESS-1'
"$client" ask point 2
heard 'switches to 2 on HEADLESS-1'
"$client" ask point 7
"$client" ask switch 2
last 'application pair active'
active 2
kill "$held"
wtype -M logo -k Tab -s 60000 & held=$!
heard 'switches to 1 on HEADLESS-1'
kill "$held"
heard 'switched'
active 2

# The windows of one, there and back.
wtype -M logo '`' -m logo
active 1
wtype -M logo '`' -m logo
active 2
wtype -M logo '`' -m logo
active 1
red pair 5 3
next() { wtype -M logo "$@" -m logo; }
now() { wait_for "[ \"\$(for id in 1 2 5; do grep \"^window \$id \" '$work/said-shell' | tail -n 1; done | grep ' state 1 ' | cut -d' ' -f2)\" = '$1' ]"; }
now 5
next '`'; now 2
next '`'; now 1
next '`'; now 5
next -M shift '~' -m shift; now 1
next -M shift '~' -m shift; now 2

# One that is only in the dock comes out of it.
wtype -M logo m -m logo
wtype -M logo m -m logo
wtype -M logo m -m logo
active 4
"$client" ask hide third
active 3
wtype -M logo -k Tab -m logo
active 4
stop
echo 'switch: applications, and the windows of one'
