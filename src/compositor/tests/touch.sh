#!/usr/bin/env bash
# A finger, which is the application's on what it draws, and the pointer where
# it drags, resizes and presses a control.
# usage: touch.sh <program> <client>
set -euo pipefail
# shellcheck source=src/compositor/tests/common.sh
. "$(dirname "$0")/common.sh"
client=$2
said=$work/said-window

point() { "$client" pointer "$@" || fail "pointer $*"; }
count() { grep -cxF -- "$1" "$said" || true; }

"$client" window touch > "$said" 2>&1 &
window=$!
wait_for 'grep -q "^window ? 300x200 at 48" "$log" && grep -q "^drawn 300x200" "$said"'

# On what it draws the finger is the application's, outside of it as well.
point 148,148 touch 168,158 1000,600 lift 640,600
wait_for '[ "$(count lifted)" = 1 ]'
[ "$(count 'touched at 100,100')" = 1 ] || fail 'the finger is not where it was put'
[ "$(count 'finger at 120,110')" = 1 ] || fail 'the application did not hear where the finger went'
[ "$(count 'finger at 952,552')" = 1 ] || fail 'the application lost the finger'
! grep -q '^button' "$said" || fail 'the finger was a button as well'

# By the title bar it moves the window, by an edge it resizes it.
point 150,60 touch 250,160 lift 640,600
wait_for 'grep -q "^window ? moved to 148,148" "$log"'
point 446,250 touch 496,250 lift 640,600
wait_for '[ "$(count "drawn 350x200")" -ge 1 ]'
[ "$(count lifted)" = 1 ] || fail 'the application was told of a finger that dragged'

# It presses the close button.
point 162,162 touch lift
wait_for '[ "$(count "activated 0")" = 1 ]'
wait "$window" || fail 'the window failed'
wait_for 'grep -q "^window closed, 0 left" "$log"'

# To an application that knows nothing of touch it is the pointer.
"$client" window > "$said" 2>&1 &
window=$!
wait_for '[ "$(grep -c "^window ? 300x200 at" "$log")" = 2 ] && grep -q "^drawn 300x200" "$said"'
at=$(sed -n 's/^window ? 300x200 at //p' "$log" | tail -n 1)
point $((at + 100)),$((at + 100)) touch lift
wait_for '[ "$(count "button 272 0")" = 1 ]'
[ "$(count 'button 272 1')" = 1 ] || fail 'the finger did not press'
point $((at + 14)),$((at + 14)) touch lift
wait "$window" || fail 'the second window failed'
wait_for 'grep -q "^window closed, 0 left" <(tail -n 1 "$log")'

stop
echo 'touch: ok'
