#!/usr/bin/env bash
# A window fills its screen, a half or a quarter of it, by keys and by being
# dragged to an edge, and has the size it had once it leaves that.
# usage: fit.sh <program> <client>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here")
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/common.sh"
client=$2
arrow() { wtype -M ctrl -M alt -k "$1" -m alt -m ctrl; }

# What they leave free is 1280x620, from 30 on.
part bar 2 13 0 30 30 0 -1 c0c0c0
part dock 2 14 0 70 70 0 -1 a0a000
red one one
drawn one 300x200
wait_for 'shows 200 150 ff0000'

# To a side and to a quarter there, and back in steps.
for step in Left:left:640x620:5:300:900:300 Right:right:640x620:1275:300:300:300 \
    Up:upper-right:640x310:1275:100:1275:500 Left:upper-left:640x310:5:100:5:500 \
    Down:left:640x620:5:500:900:300 Down:lower-left:640x310:5:500:5:100 \
    "Down:back in its place:300x200:200:150:900:300" \
    Up:zoomed:1280x620:1275:300:5:15 Down:unzoomed:300x200:200:150:900:300; do
    IFS=: read -r key name size x y otherX otherY <<< "$step"
    arrow "$key"
    last "window one $name"
    drawn one "$size"
    wait_for "shows $x $y ff0000"
    shows "$otherX" "$otherY" ff0000 && fail "one that is $name is at $otherX,$otherY too"
done
# There is no less than its own place.
arrow Down

# Dragged to an edge: it is shown where it would go, until it leaves the edge or
# is let go of there.
mkfifo "$work/hand"
"$client" pointer 148,90 down 200,200 0,300 wait 300,300 up < "$work/hand" &
exec 4> "$work/hand"
last 'window one would be left'
wait_for 'hides 600 500 1e2128'
# With round corners, as the window will have.
shows 0 30 1e2128 || fail 'what it would fill has square corners'
echo >&4
exec 4>&-
wait_for 'shows 600 500 1e2128'
grep -q '^window one moved to 200,288$' "$log" || fail 'it is not where it was dragged to'
"$client" pointer 300,295 down 400,400 1279,640 up
last 'window one lower-right'
grep -q '^window one would be lower-right$' "$log" || fail 'it is not shown where it would go'
drawn one 640x310
# Away from there it has its own size, held as far along as it was.
"$client" pointer 960,350 down 900,360 800,300 up
last 'window one moved to 650,290'
drawn one 300x200
"$client" pointer 800,300 down 800,200 800,0 up
last 'window one zoomed'
drawn one 1280x620
arrow Down
last 'window one unzoomed'
drawn one 300x200
wait_for 'shows 660 480 ff0000'

# The same from the Window menu, by way of the shell.
"$client" ask left 1
last 'window one left'
drawn one 640x620
"$client" ask left 9
"$client" ask center 1
last 'window one centered at 490,240'
drawn one 300x200
"$client" ask zoom 1
last 'window one zoomed'
drawn one 1280x620
"$client" ask zoom 1
last 'window one unzoomed'
drawn one 300x200
"$client" pointer 500,245 down 520,265 600,345 up
wait_for 'grep -q "^window one moved" <(tail -n 1 "$log")'
"$client" ask center 1
last 'window one centered at 490,240'
"$client" ask lower-right 1
last 'window one lower-right'
"$client" ask restore 1
last 'window one back in its place'
drawn one 300x200
"$client" ask minimize 1
wait_for 'grep -q "^window one minimized" "$log"'
"$client" ask left 1
"$client" ask activate 1
wait_for 'grep -q "^window one out of the dock" "$log"'
! grep -q '^window one left$' <(sed -n '/^window one minimized/,$p' "$log") || fail 'a minimized window was fitted'
# Where it was before all this.
"$client" pointer 500,245 down 520,265 660,295 up
last 'window one moved to 650,290'

# No screen is left through an edge that another one is beyond.
kill -USR1 "$compositor"
wait_for 'grep -q "^output HEADLESS-2" "$log"'
before=$(grep -c 'would be' "$log")
# Of 1920 now: at 1279, and at the end.
"$client" pointer 533,300 down 700,300 853,300 1280,300 1000,300 up
wait_for 'grep -q "^window one moved" <(tail -n 1 "$log")'
[ "$(grep -c 'would be' "$log")" = $((before + 1)) ] || fail 'it would fit at an edge between two screens'
[ "$(grep 'would be' "$log" | tail -n 1)" = 'window one would be right' ] || fail 'it would not fit at the end of the second screen'
stop
echo 'fit: halves, quarters and all of the screen, by keys and by dragging'
