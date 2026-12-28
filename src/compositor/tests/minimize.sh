#!/usr/bin/env bash
# What the shell is told of windows, and does with them: one that is minimized
# is off the screen and gets no keys, until the shell brings it back.
# usage: minimize.sh <program> <client>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here")
# shellcheck source=src/compositor/tests/common.sh
. "$(dirname "$0")/common.sh"
client=$2
hears() { wait_for "[ \"\$(tail -n 1 '$work/said-shell')\" = '$1' ]"; }
open() { foot --app-id="$1" --title="$2" --window-size-pixels=500x300 -o locked-title=yes sh -c "read line; echo \"\$line\" > $work/$1" 2> "$work/said-$1" & }

open one First
wait_for 'grep -q "^window one" "$log"'
"$client" windows > "$work/said-shell" 2>&1 &
hears 'window 1 state 1 of one: First'
open two Second
hears 'window 2 state 1 of two: Second'
at=$(sed -n 's/^window two .* at //p' "$log")
# Of the second alone: past the right edge of the first.
right=$((at + 495))
shot both
[ "$(pixel both "$right" 200)" != "$desktop" ] || fail 'the second window is not where it should be'

# Command-M. The other is active then, and gets what is typed.
wtype -M logo m -m logo
hears 'window 1 state 1 of one: First'
grep -qx 'window 2 state 2 of two: Second' "$work/said-shell" || fail 'the shell is not told of the minimized window'
away() { shot away; [ "$(pixel away "$right" 200)" = "$desktop" ]; }
wait_for away
"$client" ask activate 9
"$client" ask activate 2
hears 'window 2 state 1 of two: Second'
back() { shot back; [ "$(pixel back "$right" 200)" = "$(pixel both "$right" 200)" ]; }
wait_for back

# With both minimized no window is active, and nothing is typed anywhere.
wtype -M logo m -m logo
hears 'window 1 state 1 of one: First'
wtype -M logo m -m logo
hears 'window 1 state 2 of one: First'
# Both are seen to go there, and one to come back.
wait_for 'grep -q "^window two in the dock" "$log" && grep -q "^window one in the dock" "$log"'
wtype -M logo -k Tab -m logo
wtype 'nobody hears' -k Return
"$client" ask activate 1
hears 'window 1 state 1 of one: First'
wtype 'hello'
wait_for 'grep -q "^window one out of the dock" "$log"'
wtype -k Return
hears 'closed 1'
[ "$(cat "$work/one")" = hello ] || fail "the first window got '$(cat "$work/one")'"

# One that is minimized can be closed as well, and so can one on its way.
"$client" ask activate 2
"$client" ask close 2
hears 'closed 2'
for way in in out; do
    open three Third
    hears "window $([ $way = in ] && echo 3 || echo 4) state 1 of three: Third"
    wtype -M logo m -m logo
    [ $way = in ] || "$client" ask activate 4
    pkill -KILL -P $$ -x foot
    hears "closed $([ $way = in ] && echo 3 || echo 4)"
done
stop
echo 'minimize: windows told of, minimized, brought back and closed by the shell'
