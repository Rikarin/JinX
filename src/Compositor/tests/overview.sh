#!/usr/bin/env bash
# All windows beside each other, as they are drawn on, and the desktops in a row
# over them: those are added, taken away, put in another order and given
# windows there.
# usage: overview.sh <program> <client>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here")
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/common.sh"
client=$2
overview() { wtype -M ctrl -k Up -m ctrl; }
beside() { wtype -M ctrl -k "$1" -m ctrl; }
full() { wtype -M logo -M ctrl f -m ctrl -m logo; }
# <text>: a line that is in the journal by now.
said() { wait_for "grep -qxF '$1' '$log'"; }

part wallpaper 0 15 0 0 -1 0 -1 204060
part bar 2 13 0 30 30 0 -1 c0c0c0
part dock 2 14 0 70 70 0 -1 a0a000
"$client" labels > "$work/said-labels" 2>&1 &
"$client" pointer 640,700
# One that draws itself anew when it is told to.
mkfifo "$work/tell"
foot --app-id=other --window-size-pixels=500x300 -o colors.background=000000 sh -c "read line < $work/tell; printf '\\033]11;#00ff00\\007'; read line; echo \"\$line\" > $work/other; read line" 2> "$work/said-other" &
wait_for 'grep -q "^window other" "$log"'
red one one

overview
last 'overview of 2 windows and 1 spaces'
wait_for 'shows 300 400 ff0000'
wait_for 'shows 800 500 000000'
# Small in the row as well, and its desktop is the one that is seen.
shows 620 77 000000 || fail 'the desktop in the row does not show its window'
# It is no picture of it: what it draws now is seen.
echo > "$work/tell"
wait_for 'shows 800 500 00ff00'
wait_for 'shows 620 77 00ff00'
# Nothing of it is for the window below, and no key.
wtype x
! grep -q '^entered' "$work/said-one" || fail 'the pointer is in a window under the overview'

# Another desktop, and a window for it.
"$client" pointer 1246,87 down up
last 'desktop 2 made'
wait_for 'grep -qx "label 1 648,46 154x83 Desktop 2" "$work/said-labels"'
"$client" pointer 800,400
wait_for 'grep -q "^label 2 .* foot$" "$work/said-labels"'
"$client" pointer 800,400 down 760,300 725,87 up
last 'window other is on desktop 2'
wait_for 'shows 690 75 00ff00'
wait_for 'shows 640 400 ff0000'
# Dropped beside them it is where it was.
"$client" pointer 640,400 down 800,600 up
wait_for 'shows 640 400 ff0000'

# To that desktop, and to one of its windows.
"$client" pointer 725,110 down up
said 'space 1 of 1'
last 'overview closed'
wait_for 'shows 200 250 00ff00'
beside Left
last 'space 0 of 1'
wait_for 'shows 200 250 ff0000'

# The other way round, and then there is one again with all that was on both.
overview
last 'overview of 1 windows and 2 spaces'
"$client" pointer 725,87 down 700,87 520,87 up
last 'space 1 is at 0'
wait_for '[ "$(grep "^label 1" "$work/said-labels" | tail -n 1)" = "label 1 648,46 154x83 Desktop 2" ]'
"$client" pointer 500,70
wait_for 'grep -qx "label 4 469,37 22x22 " "$work/said-labels"'
"$client" pointer 480,48 down up
said 'desktop 1 gone, 1 left'
wait_for 'shows 800 500 00ff00'
wait_for 'shows 300 400 ff0000'
# The last one stays.
"$client" pointer 565,48 down up
last 'overview closed'
[ "$(grep -c ' gone, ' "$log")" = 1 ] || fail 'the last desktop is gone'

# The window that is pressed is the active one.
overview
wait_for '[ "$(grep -c "^overview of" "$log")" = 3 ]'
"$client" pointer 800,400 down up
# Who types at once is not kept waiting.
wtype 'typed' -k Return
wait_for '[ -s "$work/other" ]'
# After the key that was no one's, and so the application's.
[ "$(cat "$work/other")" = typed ] || fail "the window that was chosen got '$(cat "$work/other")'"
last 'overview closed'
wait_for 'shows 200 250 00ff00'
overview
wait_for '[ "$(grep -c "^overview of" "$log")" = 4 ]'
wtype -k Escape
last 'overview closed'

# One that has the whole screen is in the row as well.
"$client" pointer 200,330 down up
full
last 'window other full-screen'
overview
last 'overview of 1 windows and 2 spaces'
wait_for 'shows 1000 10 c0c0c0'
"$client" pointer 555,110 down up
said 'space 0 of 1'
last 'overview closed'
wait_for 'shows 200 250 ff0000'

# Three fingers pull what is seen along, and let go of it where it is nearer to.
mkfifo "$work/fingers"
"$client" pointer 640,600 swipe 500,600 400,600 wait 380,600 unswipe < "$work/fingers" &
exec 5> "$work/fingers"
# Half of each: the window that has the screen comes from the right.
wait_for 'shows 1000 300 00ff00'
shows 300 100 204060 || fail 'the other space does not go with the fingers'
shows 200 250 ff0000 && fail 'the space that is left stays'
# They keep hold of it, whatever comes on the screen meanwhile.
part late 3 0 200 100 0 0 -1 ff00ff
late=$!
wait_for 'shows 640 360 ff00ff'
sleep 0.5
shows 1000 300 00ff00 || fail 'the fingers have lost the space'
shows 300 100 204060 || fail 'the fingers have lost the space'
kill "$late"
wait_for 'hides 640 360 ff00ff'
echo >&5
exec 5>&-
last 'space 1 of 1'
wait_for 'shows 200 250 00ff00'
# Too little, and slowly: it comes back.
mkfifo "$work/slow"
"$client" pointer 640,600 swipe 660,600 690,600 wait unswipe < "$work/slow" &
exec 5> "$work/slow"
wait_for 'shows 20 300 204060'
# For longer than what still is a throw.
sleep 0.2
echo >&5
exec 5>&-
wait_for 'shows 20 300 00ff00'
last 'space 1 of 1'

# Up is the overview, as far as they go.
mkfifo "$work/up"
"$client" pointer 640,600 swipe 640,560 640,500 wait 640,340 unswipe 640,200 swipe 640,300 640,500 unswipe < "$work/up" &
exec 5> "$work/up"
wait_for 'hides 20 300 00ff00'
[ "$(tail -n 1 "$log")" = 'space 1 of 1' ] || fail 'the overview did not wait for the fingers'
echo >&5
exec 5>&-
last 'overview closed'

# What the screens do meanwhile closes it: one is plugged in, and pulled out with
# the overview on both, and the GPU is reset.
for signal in USR1 USR2 ALRM; do
    # Of both there is no picture of this size.
    [ "$signal" = USR2 ] || wait_for 'shows 200 250 00ff00'
    n=$(grep -c '^overview of' "$log") || true
    overview
    wait_for '[ "$(grep -c "^overview of" "$log")" -gt '"$n"' ]'
    n=$(grep -c '^overview closed' "$log") || true
    kill -"$signal" "$compositor"
    wait_for '[ "$(grep -c "^overview closed" "$log")" -gt '"$n"' ]'
done
stop
echo 'overview: live windows, and desktops to add, take away, move and fill'
