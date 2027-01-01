#!/usr/bin/env bash
# How long frames take is counted, and said when asked; and another renderer takes
# over, as it would after a GPU was reset, and draws the same. The window here is
# of a single color, which no renderer has to keep.
# usage: frames.sh <program> <client>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here")
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/common.sh"
client=$2

# No screen is a GPU's here.
grep -q '^drawn by the processor$' "$log" || fail 'it does not say what draws'
"$client" window > "$work/said-window" 2>&1 &
wait_for 'grep -q "^drawn 300x200" "$work/said-window"'
"$client" pointer 900,600
wait_for 'shot bare; [ "$(pixel bare 260 148)" = ff0000 ]'
mkfifo "$work/orders"
"$client" glass 200,100,400,100 < "$work/orders" > "$work/said-glass" 2>&1 & glass=$!
exec 4> "$work/orders"
wait_for 'grep -q "^shown" "$work/said-glass"'
wait_for 'shot before; [ "$(pixel before 356 148 | cut -c1-2)" != "$(pixel before 580 148 | cut -c1-2)" ]'

kill -HUP "$compositor"
wait_for 'grep -qE "^frames of [^ ]+: [1-9][0-9]* frames, half within [0-9]+\.[0-9] ms, 99 of 100 within [0-9]+\.[0-9] ms, the longest [0-9]+\.[0-9] ms, [0-9]+ late$" "$log"'

kill -ALRM "$compositor"
wait_for '[ "$(grep -c "^drawn by" "$log")" = 2 ]'
# All is there as it was, and what is drawn from then on as well.
wait_for 'shot now; cmp -s "$work/now.ppm" "$work/before.ppm"'
echo gone >&4
wait_for 'grep -q "^now gone" "$work/said-glass"'
exec 4>&-
wait "$glass" || fail 'the glass failed'
wait_for 'shot now; cmp -s "$work/now.ppm" "$work/bare.ppm"'

stop
echo 'frames: counted, and drawn on by another renderer'
