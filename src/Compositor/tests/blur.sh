#!/usr/bin/env bash
# What is behind glass is blurred, only where the client said, whatever part of
# the screen is drawn again; and it is gone with the glass.
# usage: blur.sh <program> <client>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here")
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/common.sh"
client=$2
red() { echo $((16#$(pixel "$1" "$2" "$3" | cut -c1-2))); }
same() { shot now; cmp -s "$work/now.ppm" "$work/$1.ppm"; }

# Red from 48 to 347 across and from 48 to 247 down.
"$client" window > "$work/said-window" 2>&1 & window=$!
wait_for 'grep -q "^drawn 300x200" "$work/said-window"'
"$client" pointer 900,600
wait_for 'shot bare; [ "$(pixel bare 260 148)" = ff0000 ]'

mkfifo "$work/orders"
"$client" glass 200,100,400,100 < "$work/orders" > "$work/said-glass" 2>&1 & glass=$!
exec 4> "$work/orders"
wait_for 'grep -q "^shown" "$work/said-glass"'
wait_for 'shot glass; [ "$(red glass 356 148)" -gt 60 ]'
# Far from its edges the window is as red as it was, near them less, and
# beyond them there is some of it, the less the further.
[ "$(pixel glass 260 148)" = ff0000 ] || fail "the middle is $(pixel glass 260 148)"
[ "$(pixel glass 347 148)" != ff0000 ] || fail 'the edge is as sharp as it was'
[ "$(red glass 356 148)" -gt "$(red glass 376 148)" ] || fail 'the blur does not fade'
[ "$(red glass 376 148)" -gt "$(red glass 420 148)" ] || fail 'the blur does not end'
# Outside of the zone nothing has changed.
for at in '356 90' '340 90' '199 148' '260 210' '600 148' '900 300'; do
    # shellcheck disable=SC2086
    [ "$(pixel glass $at)" = "$(pixel bare $at)" ] || fail "changed outside of the zone, at $at"
done

# Drawing a part of it again, or what is right beside it, blurs nothing twice.
"$client" pointer 360,148 400,120 195,95 560,230 620,150 900,600
wait_for 'same glass'
# With the window gone nothing of it is left.
"$client" pointer 62,62 down up 900,600
wait "$window"
wait_for 'shot empty; [ "$(pixel empty 260 148)" = "$(pixel empty 580 148)" ] && [ "$(pixel empty 356 148)" = "$(pixel empty 580 148)" ]'

# Another zone, none, and no object any more.
"$client" window > "$work/said-second" 2>&1 4>&- &
wait_for 'grep -q "^drawn 300x200" "$work/said-second"'
wait_for '[ "$(grep -c "^window ? 300x200 at" "$log")" = 2 ]'
place=$(sed -n 's/^window ? 300x200 at \([0-9]*\)$/\1/p' "$log" | tail -n 1)
wait_for 'shot second; [ "$(pixel second $((place + 10)) $((place + 150)))" != "$desktop" ]'
for order in 0,0,1280,720 none; do
    echo "$order" >&4
    wait_for "grep -q '^now $order' '$work/said-glass'"
    if [ "$order" = none ]; then
        wait_for '[ "$(shot now; pixel now "$((place + 299))" "$((place + 100))")" = ff0000 ]'
    else
        wait_for 'shot now; [ "$(pixel now "$((place + 299))" "$((place + 100))")" != ff0000 ]'
    fi
done
echo gone >&4
wait_for "grep -q '^now gone' '$work/said-glass'"
exec 4>&-
wait "$glass" || fail 'the glass failed'

# What hangs out of the screen is not drawn: not on its other side, and not past
# its end, which is no memory of the screen's.
wait_for 'shot whole; [ "$(pixel whole "$((place + 10))" "$((place + 150))")" = ff0000 ]'
for corner in 700,100 -700,-100; do
    "$client" glass 0,0,1280,720 "$corner" < "$work/orders" > "$work/said-glass" 2>&1 & glass=$!
    exec 4> "$work/orders"
    wait_for 'grep -q "^shown" "$work/said-glass"'
    "$client" pointer 900,600 901,601
    shot out
    for at in "$((place + 10)) $((place + 150))" "$((place + 10)) $((place + 190))"; do
        [ "$corner" != 700,100 ] || [ "$(pixel out $at)" = ff0000 ] || fail "drawn on the other side, at $at"
    done
    kill -0 "$compositor" || fail 'it did not live through glass out of the screen'
    exec 4>&-
    wait "$glass" || fail 'the glass failed'
done

stop
echo 'blur: behind glass, in its zone alone, once, and gone with it'
