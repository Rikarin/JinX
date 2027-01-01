#!/usr/bin/env bash
# What applications ask for beside windows: to hold the pointer, to keep the
# screen on, to activate one another, and to copy, paste and drag between them.
# usage: requests.sh <program> <client>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here")
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/common.sh"
client=$2
point() { "$client" pointer "$@" || fail "pointer $*"; }
# <part> <line>: how often it has said that.
said() { grep -cxF -- "$2" "$work/said-$1" || true; }
says() { wait_for "[ \"\$(said $1 '$2')\" -ge ${3:-1} ]"; }
logs() { wait_for "grep -q '$1' '$log'"; }
at=0
opens() {
    : > "$work/said-$1"
    "$client" requests "$1" > "$work/said-$1" 2>&1 < "${2:-/dev/null}" &
    opened=$!
    says "$1" shown
    logs "^window $1 300x200 at"
    at=$(sed -n "s/^window $1 300x200 at //p" "$log" | tail -n 1)
}
closes() {
    local left
    kill "$1"
    left=$(grep -c '^window closed' "$log" || true)
    wait_for "[ \"\$(grep -c '^window closed' '$log')\" -gt $left ] || ! kill -0 $1 2>/dev/null"
}

# Locked, it stays where it is, and the client hears how far the mouse went.
opens lock; lock=$opened
point $((at + 100)),$((at + 100))
says lock held
point by30,-12 by500,0
says lock 'moved 30,-12'
says lock 'moved 500,0'
[ "$(said lock 'at 130,88')" = 0 ] || fail 'a locked pointer moved'
# Another window becomes the active one: the pointer is free, and no longer than
# the window it is on is another.
opens confine; confine=$opened
says lock 'let go'
wtype -M logo -k Tab -m logo
point $((at - 36 + 50)),$((at + 20)) by0,0
says lock held 2
# It gives the pointer up, which comes out where it says.
point down up
logs '^pointer let go'
says lock 'at 20,30'

# Confined, it goes as far as the window does.
wtype -M logo -k Tab -m logo
point $((at + 200)),$((at + 150))
says confine held
point by5000,0
says confine 'at 299,150'
point by-20,20
says confine 'at 279,170'
[ "$(said confine left)" -le 1 ] || fail 'a confined pointer left'
closes "$confine"; closes "$lock"
logs '^window closed, 0 left'

# Only the shell hears that nothing is done.
: > "$work/said-idle"
"$client" idle 100 > "$work/said-idle" 2>&1 & idle=$!
says idle ready
says idle idle
point 600,600
says idle busy
# With a window that keeps the screen on, nothing is said, until it is in the dock.
opens wakeful; wakeful=$opened
logs '^kept awake'
wtype -M logo m -m logo
logs '^no longer kept awake'
count=$(said idle idle)
says idle idle $((count + 1))
closes "$wakeful"
kill "$idle"

# One is made active for a press in another, and for nothing else.
mkfifo "$work/tokens"
exec 4<> "$work/tokens"
opens opened "$work/tokens"
opens opener; opener=$opened
echo >&4
logs '^window opened not activated: nothing was done for it'
point $((at + 100)),$((at + 100)) down up
wait_for 'grep -q "^token" "$work/said-opener"'
sed -n 's/^token //p' "$work/said-opener" >&4
logs '^window opened activated by another'
# A second time it is worth nothing.
wtype -M logo -k Tab -m logo
sed -n 's/^token //p' "$work/said-opener" >&4
says opened asked 3
[ "$(grep -c 'opened activated by another' "$log")" = 1 ] || fail 'a token was good for twice'
closes "$opener"
exec 4>&-

# Dragged from one application to another, and to where nothing takes it.
opens target; target=$opened there=$at
opens source; source=$opened
mkfifo "$work/hand"
exec 4<> "$work/hand"
# <x,y> <line of the target's>: to there, and lets go once both have heard.
drags() {
    "$client" pointer $((at + 290)),$((at + 150)) down $((at + 295)),$((at + 160)) wait "$1" wait up <&4 & hand=$!
    wait_for 'grep -q "^drag entered" "$work/said-source"'
    echo >&4
    wait_for "$2"
    echo >&4
    wait "$hand" || fail 'the drag went wrong'
}
drags $((there + 5)),$((there + 40)) 'grep -q "^drag entered at 5,40" "$work/said-target"'
says target 'dropped on'
says source 'drag dropped'
closes "$source"
opens source; source=$opened
drags 900,650 'grep -q "^drag left" "$work/said-source"'
exec 4>&-
says source 'drag canceled'
[ "$(said target 'dropped on')" = 1 ] || fail 'what was let go of elsewhere was dropped'
# The pointer is an ordinary one again.
point $((at + 20)),$((at + 20))
says source 'entered at 20,20'
closes "$source"; closes "$target"

# Another toolkit's: a word that is selected is pasted by the middle button, and
# one that is copied by the keyboard.
foot --app-id=from --window-size-pixels=400x200 sh -c 'printf "copied"; exec sleep infinity' 2> "$work/said-from" &
logs '^window from '
from=$(sed -n 's/^window from [0-9]*x[0-9]* at //p' "$log")
foot --app-id=to --window-size-pixels=400x200 sh -c "
    full() { while read -r line; do [ -z \"\$line\" ] || break; done; echo \"\$line\"; }
    full > $work/part; mv $work/part $work/pasted; full > $work/part; mv $work/part $work/copied; exec sleep infinity" 2> "$work/said-to" &
logs '^window to '
to=$(sed -n 's/^window to [0-9]*x[0-9]* at //p' "$log")
stop_at=$((from + 12)),$((from + 34))
paste_at=$((to + 380)),$((to + 100))
# Each is seen beside the other: one at the left, one at the right.
paste() {
    point "$stop_at" down up down up
    wtype -M ctrl -M shift c -m shift -m ctrl
    point "$paste_at" down up down3 up3
    wtype -k Return
}
wait_for 'paste; [ -s "$work/pasted" ]'
[ "$(cat "$work/pasted")" = copied ] || fail "the middle button pasted '$(cat "$work/pasted")'"
wait_for 'wtype -M ctrl -M shift v -m shift -m ctrl -k Return; [ -s "$work/copied" ]'
[ "$(cat "$work/copied")" = copied ] || fail "the keyboard pasted '$(cat "$work/copied")'"
wtype -M logo q -m logo
kill "$(jobs -p | tail -n 1)" 2> /dev/null || true
echo 'requests: held, kept awake, activated, dragged, copied and pasted'
for left in $(jobs -p); do [ "$left" = "$compositor" ] || kill "$left" 2> /dev/null || true; done
wait_for 'grep -q "^window closed, 0 left" <(grep "^window" "$log" | tail -n 1)'
stop
