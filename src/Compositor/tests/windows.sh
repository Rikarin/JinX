#!/usr/bin/env bash
# Opens two terminals in the compositor, types into them and looks at the pixels.
# usage: windows.sh <program>
set -euo pipefail
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/common.sh"

expect() {
    local file=$1 x=$2 y=$3 what=$4 found
    found=$(pixel "$file" "$x" "$y")
    case $what in
        desktop) [ "$found" = "$desktop" ] ;;
        window)  [ "$found" != "$desktop" ] && [ -n "$found" ] ;;
    esac || fail "$file at $x,$y is $found, not the $what"
}
shot empty
foot --app-id=one --window-size-pixels=500x300 sh -c "read line; echo \"\$line\" > $work/one" 2> "$work/said-one" &
wait_for 'grep -q "^window one" "$log"'
foot --app-id=two --window-size-pixels=500x300 sh -c "read line; echo \"\$line\" > $work/two" 2> "$work/said-two" &
wait_for 'grep -q "^window two" "$log"'
shot both

wtype 'Hello, JinX' -k Return
wait_for 'grep -q "^window closed, 1 left" "$log"'
[ "$(cat "$work/two")" = 'Hello, JinX' ] || fail "the second window got '$(cat "$work/two")'"
[ ! -e "$work/one" ] || fail 'the first window was typed into as well'
shot first

wtype 'now the first' -k Return
wait_for 'grep -q "^window closed, 0 left" "$log"'
[ "$(cat "$work/one")" = 'now the first' ] || fail "the first window got '$(cat "$work/one")'"

# One that fills the screen, taken back to a window with a shadow and zoomed
# again. foot does not speak jinx-shell-v1.
foot --app-id=three --window-size-pixels=500x300 -o key-bindings.maximize=Control+m sh -c 'read line' 2> "$work/said-three" &
wait_for 'grep -q "^window three" "$log"'
wtype -M ctrl m -m ctrl
wait_for 'grep -q "^window three zoomed" "$log"'
filled() { shot zoomed; [ "$(pixel zoomed 1270 700)" != "$desktop" ] && [ "$(pixel zoomed 640 5)" != "$desktop" ]; }
wait_for filled
# To the very edges, and its corners are round as ever.
[ "$(pixel zoomed 1279 700)" = "$(pixel zoomed 1270 700)" ] || fail 'a zoomed window does not reach the edge'
[ "$(pixel zoomed 1279 719)" != "$(pixel zoomed 1270 700)" ] || fail 'a zoomed window has square corners'
wtype -M ctrl m -m ctrl
wait_for 'grep -q "^window three unzoomed" "$log"'
at=$(sed -n 's/^window three .* at //p' "$log")
shrunk() { shot shrunk; [ "$(pixel shrunk 1278 718)" = "$desktop" ] && [ "$(pixel shrunk $((at + 5)) $((at + 5)))" != "$desktop" ]; }
wait_for shrunk
[ "$(pixel shrunk $((at - 5)) $((at + 100)))" != "$desktop" ] || fail 'a window that asks for no shadow has none'
wtype -k Return
wait_for '[ "$(grep -c "^window closed, 0 left" "$log")" = 2 ]'
foot --app-id=four --maximized sh -c 'read line' 2> "$work/said-four" &
wait_for 'grep -q "^window four zoomed" "$log"'
wait_for filled
wtype -k Return
wait_for '[ "$(grep -c "^window closed, 0 left" "$log")" = 3 ]'

for at in '20 20' '60 200' '580 370'; do expect empty $at desktop; done
expect both 20 20 desktop
expect both 60 200 window
expect both 580 370 window
expect both 700 500 desktop
expect first 60 200 window
expect first 580 370 desktop
stop
echo 'windows: shown, typed into, zoomed, closed'
