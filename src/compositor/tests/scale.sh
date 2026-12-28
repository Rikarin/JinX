#!/usr/bin/env bash
# A screen with two pixels to a unit: windows are as large in units, and what the
# compositor draws has all the pixels.
# usage: scale.sh <program> <client>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--scale 2 --shell-cgroup "$here")
# shellcheck source=src/compositor/tests/common.sh
. "$(dirname "$0")/common.sh"
client=$2
is() { [ "$(pixel "$1" "$2" "$3")" = "$4" ] || fail "$1 at $2,$3 is $(pixel "$1" "$2" "$3"), not $4"; }
is_not() { [ "$(pixel "$1" "$2" "$3")" != "$4" ] || fail "$1 at $2,$3 is $4"; }
red=ff0000
grep -q '^output HEADLESS-1 1280x720, 2 to a unit' "$log" || fail 'the screen is not at 2'

# 300x200 at 48 is 600x400 at 96, with corners of 20.
"$client" window > "$work/said-window" 2>&1 & window=$!
wait_for 'grep -q "^drawn 300x200" "$work/said-window"'
wait_for 'shot open; [ "$(pixel open 400 300)" = ff0000 ]'
is open 97 300 $red; is open 694 300 $red; is_not open 95 300 $red; is_not open 696 300 $red
for at in '100 100' '691 100' '100 491' '691 491'; do
    # shellcheck disable=SC2086
    is_not open $at $red
done
is open 103 103 $red; is open 688 488 $red; is open 116 96 $red

# The cursors: each with a place that is black, and one that is white, which are
# a pixel of the screen apart. The pointer is placed by the screen's pixels.
cursor() {
    "$client" pointer "$1"
    grim -c -t ppm "$work/cursor.ppm"
}
cursor 702,300; is cursor 702 300 000000; is cursor 714 300 000000; is cursor 690 300 000000
cursor 700,500; is cursor 710 510 000000; is cursor 690 490 000000; is_not cursor 710 490 000000
cursor 1000,600; is cursor 1003 608 000000; is cursor 998 608 ffffff

# A press is where it is seen, and an edge follows the pointer.
"$client" pointer 296,296 down up 1000,600
wait_for 'grep -q "^at 100,100" "$work/said-window"'
"$client" pointer 702,300 down 722,300 742,300 up 1000,600
wait_for 'grep -q "^drawn 320x200" "$work/said-window"'
wait_for 'shot wide; [ "$(pixel wide 734 300)" = ff0000 ]'

# Glass is blurred by as much, and in its zone alone.
"$client" glass 100,50,400,100 < /dev/zero > "$work/said-glass" 2>&1 & glass=$!
wait_for 'grep -q "^shown" "$work/said-glass"'
wait_for 'shot glass; [ "$((16#$(pixel glass 750 200 | cut -c1-2)))" -gt 60 ]'
is glass 400 200 $red
for at in '750 90' '750 310' '190 200' '1010 200'; do
    # shellcheck disable=SC2086
    is glass $at "$(pixel wide $at)"
done
kill -KILL "$glass"

# It flies as well, and what it leaves is as it was.
wtype -M logo m -m logo
wait_for 'grep -q "^window ? in the dock" "$log"'
wait_for 'shot away; [ "$(pixel away 400 300)" = "$desktop" ]'
"$client" ask activate 1
wait_for 'grep -q "^window ? out of the dock" "$log"'
wait_for 'shot back; [ "$(pixel back 400 300)" = ff0000 ]'
is_not back 100 100 $red; is back 103 103 $red
kill "$window"
wait_for 'grep -q "^window closed, 0 left" "$log"'

stop
echo 'scale: at two pixels to a unit, corners, cursors, glass and a flight are as sharp as the screen'
