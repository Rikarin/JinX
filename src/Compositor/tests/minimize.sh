#!/usr/bin/env bash
# What the shell is told of windows, and does with them: one that is minimized
# is off the screen and gets no keys, until the shell brings it back.
# usage: minimize.sh <program> <client>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here")
# shellcheck source=src/Compositor/tests/common.sh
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
wtype 'nobody hears' -k Return
# From one application to another brings back the one that was active last.
wtype -M logo -k Tab -m logo
hears 'window 1 state 1 of one: First'
wtype 'hello'
wait_for 'grep -q "^window one out of the dock" "$log"'
wtype -k Return
hears 'closed 1'
[ "$(cat "$work/one")" = hello ] || fail "the first window got '$(cat "$work/one")'"

# An application is hidden with all its windows: by Command-H, by the shell, and
# all others by Command-Option-H. Activating one shows them again.
states() { wait_for "[ \"\$(for id in $1; do grep \"^window \$id \" '$work/said-shell' | tail -n 1 | cut -d' ' -f4; done | tr '\n' ' ')\" = '$2 ' ]"; }
open pair Left
hears 'window 3 state 1 of pair: Left'
open pair Right
hears 'window 4 state 1 of pair: Right'
shot pair
wtype -M logo h -m logo
states '2 3 4' '2 4 4'
seen() { shot seen; [ "$(pixel seen "$1" 300)" = "$desktop" ]; }
wait_for 'seen 400'
"$client" ask activate 3
states '2 3 4' '2 1 0'
same() { shot seen; [ "$(pixel seen 400 300)" = "$(pixel pair 400 300)" ]; }
wait_for same
"$client" ask activate 2
states '2 3 4' '1 0 0'
wtype -M logo -M alt h -m alt -m logo
states '2 3 4' '1 4 4'
"$client" ask all ''
states '2 3 4' '1 0 0'
# All of one's windows come before the others', and go to the dock together.
"$client" ask raise pair
states '2 3 4' '0 1 0'
wtype -M logo -M alt m -m alt -m logo
states '2 3 4' '1 2 2'
"$client" ask activate 4
"$client" ask activate 3
"$client" ask minimize-all pair
states '2 3 4' '1 2 2'
"$client" ask activate 4
"$client" ask activate 3
"$client" ask activate 2
states '2 3 4' '1 0 0'
"$client" ask others pair
states '2 3 4' '4 1 0'
"$client" ask hide pair
states '2 3 4' '4 4 4'
"$client" ask hide ''
"$client" ask activate 2
states '2 3 4' '1 4 4'
"$client" ask all ''
"$client" ask quit pair
wait_for "grep -qx 'closed 3' '$work/said-shell' && grep -qx 'closed 4' '$work/said-shell'"
wtype -M logo m -m logo
states 2 2

# One that is minimized can be closed as well, and so can one on its way.
"$client" ask activate 2
"$client" ask close 2
hears 'closed 2'
for way in in out; do
    open three Third
    hears "window $([ $way = in ] && echo 5 || echo 6) state 1 of three: Third"
    wtype -M logo m -m logo
    [ $way = in ] || "$client" ask activate 6
    kill -KILL "$!"
    hears "closed $([ $way = in ] && echo 5 || echo 6)"
done

# Command-Option-Escape is for the shell, which can end an application. One that
# does not answer is ended just so, and no other with it.
wtype -M logo -M alt -k Escape -m alt -m logo
hears 'asked to end one'
open stuck Stuck
stuck=$!
hears 'window 7 state 1 of stuck: Stuck'
kill -STOP "$stuck"
"$client" ask end nobody
"$client" ask end stuck
wait_for "! kill -0 $stuck 2> /dev/null"
hears 'closed 7'
stop
echo 'minimize: windows told of, minimized, brought back, closed and ended by the shell'
