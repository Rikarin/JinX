#!/usr/bin/env bash
# Opens two terminals in the trial, types into them and looks at the pixels.
# usage: windows.sh <program>
set -euo pipefail
# shellcheck source=src/compositor-trial/tests/common.sh
. "$(dirname "$0")/common.sh"

# <file> <x> <y>: the pixel of a 1280x720 PPM, as six hex digits.
pixel() { od -An -tx1 -j $((16 + ($3 * 1280 + $2) * 3)) -N 3 "$work/$1.ppm" | tr -d ' \n'; }
expect() {
    local file=$1 x=$2 y=$3 what=$4 found
    found=$(pixel "$file" "$x" "$y")
    case $what in
        desktop) [ "$found" = 0000ff ] ;;
        window)  [ "$found" != 0000ff ] && [ -n "$found" ] ;;
    esac || fail "$file at $x,$y is $found, not the $what"
}
shot() {
    grim -t ppm "$work/$1.ppm" 2>> "$work/said-grim"
    [ "$(head -c 16 "$work/$1.ppm" | tr '\n' ' ')" = 'P6 1280 720 255 ' ] || fail "$1.ppm is not 1280x720"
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

for at in '50 50' '300 200' '650 455'; do expect empty $at desktop; done
expect both 50 50 desktop
expect both 110 300 window
expect both 650 455 window
expect both 700 500 desktop
expect first 300 200 window
expect first 650 455 desktop
stop
echo 'windows: shown, typed into, closed'
