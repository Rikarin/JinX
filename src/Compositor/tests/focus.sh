#!/usr/bin/env bash
# The desktop itself is active after a press on it: no window is, none gets what
# is typed, and that stays so until a window is pressed or asked for.
# usage: focus.sh <program> <client>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here")
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/common.sh"
client=$2
hears() { wait_for "[ \"\$(tail -n 1 '$work/said-menus')\" = '$1' ]"; }
state() { wait_for "[ \"\$(grep '^window $1 ' '$work/said-windows' | tail -n 1 | cut -d' ' -f4)\" = $2 ]"; }
open() { foot --app-id="$1" --window-size-pixels=500x300 sh -c "read line; echo \"\$line\" > $work/$1" 2> "$work/said-$1" & }

"$client" menus-shown > "$work/said-menus" 2>&1 &
"$client" windows > "$work/said-windows" 2>&1 &
hears 'the desktop'
# A wallpaper that wants the keyboard, as the shell's does.
"$client" part 0 15 0 0 -1 2 -1 203040 > "$work/said-part" 2>&1 &
wait_for 'grep -q "^size 1280x720" "$work/said-part"'
wait_for 'grep -q "^part test" "$log"'
open one
hears 'application one'
open two
hears 'application two'
state 1 0
state 2 1

for button in 'down up' 'down2 up2'; do
    # shellcheck disable=SC2086
    "$client" pointer 1000,600 $button
    hears 'the desktop'
    state 1 0
    state 2 0
    wtype 'nobody hears'
    # Command-Tab goes back to the window that was active.
    wtype -M logo -k Tab -m logo
    hears 'application two'
done
[ "$(grep -c '^pressed second' "$work/said-part")" = 1 ] || fail 'the wallpaper heard another press of the second button'

# With Control it is a press of the second button, to the wallpaper too.
wtype -M ctrl -s 2000 -m ctrl & held=$!
wait_for '"$client" pointer 1000,600 down up; [ "$(grep -c "^pressed second" "$work/said-part")" -gt 1 ]'
wait "$held"
hears 'the desktop'
wtype -M logo -k Tab -m logo
hears 'application two'

# A window that closes behind it makes no other active.
"$client" pointer 1000,600 down up
hears 'the desktop'
"$client" ask close 1
wait_for "grep -qx 'closed 1' '$work/said-windows'"
state 2 0
[ "$(tail -n 1 "$work/said-menus")" = 'the desktop' ] || fail 'a window became active for another closing'
at=$(sed -n 's/^window two .* at //p' "$log")
"$client" pointer "$((at + 200)),$((at + 150))" down up
hears 'application two'
state 2 1

# A window of the shell's own comes in front without the keys, and is no
# application to go to.
red io.jinx.Shell work
[ "$(tail -n 1 "$work/said-menus")" = 'application two' ] || fail 'the window of the shell took the keys'
state 2 1
wtype -M logo -k Tab -k Tab -m logo
hears 'application two'
kill %% 2> /dev/null || true
wait_for "grep -qx 'closed 3' '$work/said-windows'"
[ "$(tail -n 1 "$work/said-menus")" = 'application two' ] || fail 'another is active for its closing'

# All others hidden, from the desktop, is all of them.
"$client" pointer 1000,600 down up
hears 'the desktop'
wtype -M logo -M alt h -m alt -m logo
state 2 4
"$client" ask activate 2
hears 'application two'
wtype hello -k Return
wait_for "grep -qx 'closed 2' '$work/said-windows'"
[ "$(cat "$work/two")" = hello ] || fail "the window got '$(cat "$work/two")'"
hears 'the desktop'

# Command-Q ends an application, but not Files, which is the desktop.
open three
hears 'application three'
open io.jinx.Files
hears 'application io.jinx.Files'
wtype -M logo q -m logo
wtype 'still here' -k Return
wait_for '[ -s "$work/io.jinx.Files" ]'
[ "$(cat "$work/io.jinx.Files")" = 'still here' ] || fail 'Files did not get what was typed after Command-Q'
hears 'application three'
wtype -M logo q -m logo
wait_for "grep -qx 'closed 3' '$work/said-windows'"
hears 'the desktop'

stop
echo 'focus: the desktop is active after a press on it, and a window again'
