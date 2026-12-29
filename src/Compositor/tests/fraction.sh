#!/usr/bin/env bash
# Screens with a fraction of a pixel to a unit: a client is told of it, and what
# it draws is shown pixel for pixel wherever its window is.
# usage: fraction.sh <program> <client> [<scale>]
set -euo pipefail
if [ $# = 2 ]; then
    for scale in 1.25 1.5; do "$0" "$@" "$scale"; done
    exit
fi

scale=$3
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
# As wide as is a whole number of units: grim draws its picture out where it is
# not, and that is blurred.
width=$([ "$scale" = 1.5 ] && echo 1296 || echo 1280)
flags=(--scale "$scale" --size "${width}x720" --shell-cgroup "$here")
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/common.sh"
client=$2
pixel() { od -An -tx1 -j $((16 + ($3 * width + $2) * 3)) -N 3 "$work/$1.ppm" | tr -d ' \n'; }
shot() { grim -t ppm "$work/$1.ppm" 2>> "$work/said-grim"; }
grep -q "^output HEADLESS-1 ${width}x720, $scale to a unit" "$log" || fail "the screen is not at $scale"
# In 120ths, as the protocol has it.
"$client" requests scaled > "$work/said-scaled" 2>&1 & scaled=$!
wait_for "grep -q '^scale $([ "$scale" = 1.5 ] && echo 180 || echo 150)\$' '$work/said-scaled'"
kill "$scaled"
wait_for 'grep -q "^window closed, 0 left" "$log"'

# <file> <x> <y>: what is written in a window there, cut out along its edges.
text() {
    python3 - "$work/$1.ppm" "$2" "$3" "$scale" "$width" <<'P'
import sys
data = open(sys.argv[1], 'rb').read()[16:]
x, y, scale, width = int(sys.argv[2]), int(sys.argv[3]), float(sys.argv[4]), int(sys.argv[5])
left, top = int(x * scale + 4), int((y + 36) * scale)
rows = [[data[(row * width + column) * 3:(row * width + column) * 3 + 3] for column in range(left, left + 260)] for row in range(top, top + 90)]
paper = rows[-1][-1]
used = [n for n, row in enumerate(rows) if any(pixel != paper for pixel in row)]
wide = [n for n in range(260) if any(row[n] != paper for row in rows)]
if not used or used[0] == 0 or wide[0] == 0:
    sys.exit()
print(len(used), b''.join(b''.join(row[wide[0]:wide[-1] + 1]) for row in rows[used[0]:used[-1] + 1]).hex())
P
}

foot --app-id=text --window-size-pixels=600x300 -o pad=12x12 \
    sh -c "printf '\n\033[?25lSphinx of quartz\n'; read line" 2> "$work/said-text" &
wait_for 'grep -q "^window text" "$log"'
at=$(sed -n 's/^window text [0-9]*x[0-9]* at //p' "$log")
wait_for 'shot now; [ -n "$(text now $at $at)" ]'
first=$(text now "$at" "$at")
x=$at y=$at
# Places are in units, and the pointer's in pixels: each step ends between two
# pixels in another way.
for step in 3 7 6 9 11; do
    # The terminal asks for the move as it hears of the press, which may be
    # after the pointer has gone on: then it is taken hold of again.
    drag() {
        # shellcheck disable=SC2046
        "$client" pointer $(python3 -c "
# The pointer goes by parts of 1280.
x, y = ($x + 60) * $scale * 1280 / $width, ($y + 10) * $scale
print('%d,%d down' % (x, y), *('%d,%d' % (x + n % 2, y) for n in range(40)), '%d,%d up 1270,710' % (x + $step, y + $step * 2))")
        [ "$(sed -n 's/^window text moved to //p' "$log" | tail -n 1)" != "${1:-}" ]
    }
    wait_for "drag '$x,$y' && grep -q '^window text moved to' '$log'"
    IFS=, read -r x y <<< "$(sed -n 's/^window text moved to //p' "$log" | tail -n 1)"
    places="${places:-} $x,$y"
    wait_for 'shot now; [ -n "$(text now $x $y)" ]'
    [ "$(text now "$x" "$y")" = "$first" ] || fail "at $x,$y the text is not as it was at $at,$at"
done
# Some of them are between two pixels, or this shows nothing.
python3 -c "import sys; sys.exit(not any(int(n) * $scale % 1 for place in '''$places'''.split() for n in place.split(',')))" \
    || fail "none of$places is between two pixels"

# The corners are as round, with the desktop outside of them.
"$client" named round > "$work/said-round" 2>&1 & round=$!
wait_for 'grep -q "^drawn 300x200" "$work/said-round"'
wait_for 'grep -q "^window round 300x200" "$log"'
at=$(sed -n 's/^window round 300x200 at //p' "$log")
read -r low high <<< "$(python3 -c "print(int($at * $scale + 0.5), int(($at + 200) * $scale + 0.5) - 1)")"
wait_for "shot now; [ \"\$(pixel now $((low + 40)) $((high - 40)))\" = ff0000 ]"
for in in 0 2; do
    [ "$(pixel now $((low + in)) $((high - in)))" != ff0000 ] || fail 'a corner is not round'
done
[ "$(pixel now $((low + 5)) $((high - 5)))" = ff0000 ] || fail 'a corner is too round'
[ "$(pixel now "$low" $((high - 40)))" = ff0000 ] || fail 'the edge is not where it should be'

# It flies into the dock and back.
wtype -M logo m -m logo
wait_for 'grep -q "^window round in the dock" "$log"'
"$client" ask activate "$(grep -c '^window [a-z]* [0-9]*x' "$log")"
wait_for 'grep -q "^window round out of the dock" "$log"'
wait_for "shot now; [ \"\$(pixel now $((low + 40)) $((high - 40)))\" = ff0000 ]"

kill "$round"; kill "$(jobs -p | sed -n 3p)" 2> /dev/null || true
for left in $(jobs -p); do [ "$left" = "$compositor" ] || kill "$left" 2> /dev/null || true; done
wait_for 'grep -q "^window closed, 0 left" <(tail -n 1 "$log")'
stop
echo "fraction: at $scale pixels to a unit what is written is as sharp everywhere"
