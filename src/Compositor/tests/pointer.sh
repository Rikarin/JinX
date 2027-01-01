#!/usr/bin/env bash
# Points, drags and resizes, and looks at the pixels and at what the client is
# told; then has the client stop answering.
# usage: pointer.sh <program> <client>
set -euo pipefail
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/common.sh"
client=$2
said=$work/said-window

point() { "$client" pointer "$@" || fail "pointer $*"; }
red() { [ "$(pixel "$1" "$2" "$3")" = ff0000 ] || fail "$1 at $2,$3 is $(pixel "$1" "$2" "$3"), not the window"; }
not_red() { [ "$(pixel "$1" "$2" "$3")" != ff0000 ] || fail "$1 at $2,$3 is the window"; }
bare() { [ "$(pixel "$1" "$2" "$3")" = "$desktop" ] || fail "$1 at $2,$3 is $(pixel "$1" "$2" "$3"), not the desktop"; }
# <file> <x> <y> <width> <height>: the red window there has round corners, 10 deep.
round() {
    local file=$1 left=$2 top=$3 right=$(($2 + $4 - 1)) bottom=$(($3 + $5 - 1)) in
    for in in 0 2; do
        not_red "$file" $((left + in)) $((top + in)); not_red "$file" $((right - in)) $((top + in))
        not_red "$file" $((left + in)) $((bottom - in)); not_red "$file" $((right - in)) $((bottom - in))
    done
    red "$file" $((left + 3)) $((top + 3)); red "$file" $((right - 3)) $((top + 3))
    red "$file" $((left + 3)) $((bottom - 3)); red "$file" $((right - 3)) $((bottom - 3))
    red "$file" $((left + 10)) "$top"; red "$file" "$left" $((top + 10))
    red "$file" $((right - 10)) "$bottom"; red "$file" "$right" $((bottom - 10))
}
count() { grep -cxF -- "$1" "$said" || true; }

"$client" window > "$said" 2>&1 &
window=$!
wait_for 'grep -q "^window ? 300x200 at 48" "$log" && grep -q "^drawn 300x200" "$said"'

# Its shadow is around it, darkest below, and as wide as the client is told.
[ "$(count 'shadow 18,12,18,24')" = 1 ] || fail 'the client was not told of its shadow'
shot open
round open 48 48 300 200; not_red open 348 150; not_red open 200 248
for at in '200 252' '200 45' '40 150' '352 150'; do
    # shellcheck disable=SC2086
    [ "$(pixel open $at)" != "$desktop" ] || fail "no shadow at $at"
done
[[ $(pixel open 200 250) < $(pixel open 200 46) ]] || fail 'the shadow does not fall down'
for at in '200 274' '200 34' '28 150' '368 150'; do
    # shellcheck disable=SC2086
    bare open $at
done

# A click goes to the client, and one on the shadow to no one.
point 148,148 down up
wait_for '[ "$(count "button 272 0")" = 1 ]'
[ "$(count 'at 100,100')" -ge 1 ] || fail 'the click is not where it was made'
point 200,262 down up 640,600
[ "$(count 'button 272 1')" = 1 ] || fail 'the shadow was clicked'

# At every edge and corner, from inside as from right outside of it, there is an
# arrow: black, and white around that.
# Each with where one of its ends is, from the middle.
for at in 49,150,6,0 44,150,6,0 346,150,6,0 351,150,6,0 200,49,0,6 200,44,0,6 200,246,0,6 200,251,0,6 \
    46,46,5,5 350,46,5,-5 46,250,5,-5 350,250,5,5; do
    IFS=, read -r x y right down <<< "$at"
    at=$x,$y
    point "$at"
    grim -c -t ppm "$work/arrow.ppm"
    [ "$(pixel arrow "$x" "$y")" = 000000 ] || fail "no arrow at $at, but $(pixel arrow "$x" "$y")"
    [ "$(pixel arrow $((x + right)) $((y + down)))" = 000000 ] && [ "$(pixel arrow $((x - right)) $((y - down)))" = 000000 ] \
        || fail "the arrow at $at lies wrong"
done
point 640,600

# Taken from outside, it is resized as well.
point 351,150 down 371,150 391,150 up 640,600
wait_for 'grep -q "^drawn 340x200" "$said"'
point 391,150 down 371,150 351,150 up 640,600
wait_for '[ "$(tail -n 1 <(grep "^drawn" "$said"))" = "drawn 300x200" ]'

# Held down, the client hears of the pointer outside of it as well.
point 148,148 down 1000,600 up 640,600
wait_for '[ "$(count "at 952,552")" -ge 1 ]'

# By the title bar the window moves. The client gets the press and no more.
point 150,60 down 250,160 up 640,600
wait_for 'grep -q "^window ? moved to 148,148" "$log"'
[ "$(count 'button 272 0')" = 2 ] || fail 'the client was told of the end of a drag'
shot moved
bare moved 60 60; round moved 148 148 300 200

# By a corner, and by the left edge, which leaves the right one in place.
point 446,346 down 496,396 up 640,600
wait_for '[ "$(count "drawn 350x250")" -ge 1 ]'
point 149,250 down 99,250 up 640,600
wait_for '[ "$(count "drawn 400x250")" -ge 1 ]'
shot resized
round resized 98 148 400 250; not_red resized 97 250; not_red resized 498 250
# No smaller than can be taken hold of.
point 99,250 down 900,250 up 640,600
wait_for '[ "$(count "drawn 64x250")" -ge 1 ]'
shot small
red small 434 250; red small 497 250; not_red small 433 250
point 435,250 down 99,250 up 640,600
wait_for '[ "$(count "drawn 400x250")" -ge 2 ]'

# The client moves itself by the right button, and by no serial it made up.
mkfifo "$work/go"
"$client" pointer 300,300 down2 wait 320,320 up2 640,600 < "$work/go" & moving=$!
exec 4> "$work/go"
wait_for '[ "$(count "asked to move")" = 1 ]'
echo >&4
exec 4>&-
wait "$moving" || fail 'the move by the client failed'
wait_for 'grep -q "^window ? moved to 118,168" "$log"'

# It stops answering: it still moves, and others open and are typed into.
kill -STOP "$window"
moved=$(grep -c 'moved to' "$log")
at=$(sed -n 's/.*moved to //p' "$log" | tail -n 1)
x=${at%,*} y=${at#*,}
point $((x + 100)),$((y + 12)) down 600,400 up 640,700
wait_for '[ "$(grep -c "moved to" "$log")" -gt "$moved" ]'
shot frozen
red frozen 600 400

# The pointer over it turns until it answers, but not beside it.
at=$(sed -n 's/.*moved to //p' "$log" | tail -n 1)
x=$((${at%,*} + 150)) y=$((${at#*,} + 100))
point $x,$y
wait_for 'grep -q "^window ? does not answer" "$log"'
seen() { grim -c -t ppm "$work/waiting.ppm"; pixel waiting "$1" "$2"; }
# Its hub is dark there, and up from that it is white.
turns() { [ "$(seen "$1" "$2")" = 2a2b2e ] && [ "$(pixel waiting "$1" $(($2 - 11)))" != 000000 ]; }
wait_for 'turns $x $y'
first=$(seen $((x + 6)) $y)
[ "$first" != ff0000 ] || fail 'there is no sail'
wait_for '[ "$(seen $((x + 6)) $y)" != "$first" ]'
point 60,60
! turns 60 60 || fail 'the pointer waits over the desktop'
point $x,$y
wait_for 'turns $x $y'
kill -CONT "$window"
wait_for '[ "$(seen $((x + 1)) $((y + 6)))" = 000000 ]'
kill -STOP "$window"
foot --app-id=other --window-size-pixels=300x200 sh -c "read line; echo \"\$line\" > $work/other" 2> "$work/said-other" &
wait_for 'grep -q "^window other" "$log"'
wtype 'still here' -k Return
wait_for '[ "$(cat "$work/other" 2>/dev/null)" = "still here" ]'
wait_for 'grep -q "^window closed, 1 left" "$log"'
kill -CONT "$window"

# The close button: let go of beside it nothing happens, on it the client is
# asked. It is at 8,8 in the window, whose bar was taken hold of at 100,12.
point 514,402 down 640,600 up
wait_for '[ "$(count "hover 0 2")" = 1 ]'
wait_for '[ "$(count "hover 0 0")" -ge 1 ]'
[ "$(count 'activated 0')" = 0 ] || fail 'a control was activated from beside it'
point 514,402 down up
wait_for '[ "$(count "activated 0")" = 1 ]'
wait "$window" || fail 'the window failed'
wait_for 'grep -q "^window closed, 0 left" "$log"'

# Command-Tab goes round the windows and Command-Q asks the active to close.
"$client" window > "$work/said-first" 2>&1 & first=$!
wait_for 'grep -q "^drawn" "$work/said-first"'
"$client" window > "$work/said-second" 2>&1 & second=$!
wait_for 'grep -q "^drawn" "$work/said-second"'
# Past a corner is what the window lies on: the first, in the second's shadow.
at=$(sed -n 's/^window ? 300x200 at //p' "$log" | tail -n 1)
shot over
round over "$at" "$at" 300 200
[[ $(pixel over "$at" "$at") =~ ^[1-9a-f][0-9a-f]0000$ ]] || fail "past the corner is $(pixel over "$at" "$at"), not the first window"
wtype -M logo '`q' -m logo
wait "$first" || fail 'the first window failed'
grep -q '^asked to close' "$work/said-first" || fail 'the wrong window was asked to close'
wtype -M logo q -m logo
wait "$second" || fail 'the second window failed'

# Nor does a client keep its corners by drawing over them once more.
mkfifo "$work/uncover"
"$client" covered < "$work/uncover" > "$work/said-covered" & covered=$!
exec 4> "$work/uncover"
wait_for 'grep -q "^shown" "$work/said-covered"'
at=$(sed -n 's/^window ? 300x200 at //p' "$log" | tail -n 1)
shot covered
round covered "$at" "$at" 300 200
echo >&4
exec 4>&-
wait "$covered" || fail 'the covered window failed'
wait_for 'grep -q "^window closed, 0 left" <(tail -n 1 "$log")'

# A window's shadow goes with its picture, not with the window.
mkfifo "$work/hide"
"$client" hidden < "$work/hide" > "$work/said-hidden" & hidden=$!
exec 4> "$work/hide"
wait_for 'grep -q "^shown" "$work/said-hidden"'
at=$(sed -n 's/^window ? 1x1 at //p' "$log" | tail -n 1)
shot shaded
[ "$(pixel shaded "$at" $((at + 5)))" != "$desktop" ] || fail 'a small window has no shadow'
echo >&4
wait_for 'grep -q "^hidden" "$work/said-hidden"'
shot unshaded
bare unshaded "$at" $((at + 5))
echo >&4
exec 4>&-
wait "$hidden" || fail 'the hidden window failed'

# A window that fills the screen can be dragged all the same. It is an ordinary
# one then, of the size it had.
"$client" large > "$work/said-large" 2>&1 & large=$!
wait_for 'grep -q "^window ? zoomed" "$log"'
wait_for 'shot large; [ "$(pixel large 1270 700)" = ff0000 ]'
# Its bar pressed twice, it is as large as before, and then fills it again: the
# press alone, by which its client asks for a move, ends nothing.
zoomed() { [ "$(grep -cE "^window \? (un)?zoomed" "$log")" = "$1" ] && [ "$(grep -E "^window \? (un)?zoomed" "$log" | tail -n 1)" = "window ? $2" ]; }
turns=$(grep -cE '^window \? (un)?zoomed' "$log")
point 640,20 down2 up2 641,20 down2 up2
wait_for "zoomed $((turns + 1)) unzoomed"
wait_for 'shot small; [ "$(pixel small 1270 700)" = "$desktop" ]'
at=$(sed -n 's/^window ? 300x200 at //p' "$log" | tail -n 1)
point $((at + 100)),$((at + 20)) down2 up2 down2 up2
wait_for "zoomed $((turns + 2)) zoomed"
wait_for 'shot large; [ "$(pixel large 1270 700)" = ff0000 ]'
point 640,20 down 650,30 660,40 700,80 740,120 up
wait_for '[ "$(tail -n 1 "$log")" = "window ? moved to 100,100" ]'
wait_for 'shot large; [ "$(pixel large 50 300)" = "$desktop" ] && [ "$(pixel large 1270 700)" = ff0000 ]'
# Moved, it is no longer one that was made large, and is made so again.
point 740,120 down2 up2 down2 up2
wait_for "zoomed $((turns + 3)) zoomed"
wait_for 'shot large; [ "$(pixel large 50 300)" = ff0000 ]'
kill "$large"
wait_for 'grep -q "^window closed, 0 left" <(tail -n 1 "$log")'

# One that sees to its own edges, as Anbu's windows do, has the same arrows: it
# says what is meant, and the compositor draws it.
foot --app-id=own sh -c 'read line' 2> "$work/said-own" & own=$!
wait_for 'grep -q "^window own [0-9]*x[0-9]* at" "$log"'
read -r wide high at <<< "$(sed -n 's/^window own \([0-9]*\)x\([0-9]*\) at \([0-9]*\)$/\1 \2 \3/p' "$log")"
arrow_at() {
    point "$1,$2"
    grim -c -t ppm "$work/arrow.ppm"
    [ "$(pixel arrow "$1" "$2")" = 000000 ] && [ "$(pixel arrow $(($1 + $3)) $(($2 + $4)))" = 000000 ] \
        && [ "$(pixel arrow $(($1 - $3)) $(($2 - $4)))" = 000000 ]
}
wait_for 'shot own; [ "$(pixel own $((at + 50)) $((at + 100)))" != "$desktop" ]'
# From a little inside as well, where its client has nothing.
for edge in "$((at + 3)) $((at + 100)) 6 0" "$((at + wide - 4)) $((at + high - 4)) 5 5" "$((at - 2)) $((at + 100)) 6 0" "$((at + wide + 1)) $((at + 100)) 6 0" "$((at + 100)) $((at + high + 1)) 0 6" \
    "$((at - 2)) $((at + high + 1)) 5 -5" "$((at + wide + 1)) $((at + high + 1)) 5 5"; do
    wait_for "arrow_at $edge"
done
arrow_at "$((at + 6))" "$((at + 100))" 6 0 && fail 'the arrow is there too far inside'
point "$((at + wide - 4)),$((at + 100))" down "$((at + wide + 46)),$((at + 100))" "$((at + wide + 96)),$((at + 100))" up
wait_for 'shot own; [ "$(pixel own $((at + wide + 60)) $((at + 100)))" != "$desktop" ]'
kill "$own"
wait_for 'grep -q "^window closed, 0 left" <(tail -n 1 "$log")'

# One that has not read for long is not kept more and more for: its connection
# is given up, which it finds as it goes on.
"$client" window > "$work/said-dead" 2>&1 & dead=$!
wait_for 'grep -q "^drawn" "$work/said-dead"'
at=$(sed -n 's/^window ? 300x200 at //p' "$log" | tail -n 1)
kill -STOP "$dead"
point $((at + 100)),$((at + 100)) many many
kill -CONT "$dead"
if wait "$dead"; then fail 'a client that did not read was kept for without end'; fi
wait_for 'grep -q "^window closed, 0 left" <(tail -n 1 "$log")'

# One that gives itself its size, and grows at the lower edge, is moved up.
"$client" fixed > "$work/said-fixed" & fixed=$!
wait_for 'grep -q "^drawn 300x200" "$work/said-fixed"'
wait_for '[ "$(tail -n 1 "$log")" = "$(grep "^window ? 300x200 at" "$log" | tail -n 1)" ]'
at=$(sed -n 's/^window ? 300x200 at //p' "$log" | tail -n 1)
point $((at + 100)),$((at + 10)) down 200,400 up
wait_for 'grep -q "^window ? moved to .*,390" "$log"'
point 200,400 down 200,525 up
wait_for 'grep -q "^window ? moved to .*,515" "$log"'
point 200,600 down3 up3
wait_for 'grep -q "^window ? grew to 350x250, now at 100,470" "$log"'
kill "$fixed"

stop

# Only the tests may type, point and look at the screen.
WAYLAND_DISPLAY='' XDG_RUNTIME_DIR=$(mktemp -d)
export XDG_RUNTIME_DIR
work=$XDG_RUNTIME_DIR log=$XDG_RUNTIME_DIR/log
"$1" --socket wayland-7 > "$log" 2>&1 &
compositor=$!
wait_for 'grep -q "^socket wayland-7" "$log"'
WAYLAND_DISPLAY=wayland-7 "$client" globals > "$work/said-globals"
grep -qx xdg_wm_base "$work/said-globals" || fail 'no windows without --testing'
if grep -E 'virtual|screencopy|capture' "$work/said-globals"; then fail 'any client can type or look at the screen'; fi
stop
echo 'pointer: clicked, dragged, resized, closed, round at the corners, and a client that hangs is no harm'
