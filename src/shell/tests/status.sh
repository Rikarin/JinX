#!/usr/bin/env bash
# A status item of an application's beside the clock: its menu opens, is chosen
# from, and it goes with its application. (The places are those of the font.)
# usage: status.sh <compositor> <shell> <folder of pictures> <compositor's test client>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here")
# shellcheck source=src/compositor/tests/common.sh
. "$(dirname "$0")/../../compositor/tests/common.sh"
client=$4
says() { wait_for "grep -q '$2' '$work/said-$1'"; }
differs() { shot now; [ "$(pixel now "$1" "$2")" != "$(pixel bare "$1" "$2")" ]; }
same() { shot now; [ "$(pixel now "$1" "$2")" = "$(pixel bare "$1" "$2")" ]; }

"$2" --pictures "$3" --wallpaper harbor --time 12:00 > "$work/said-shell" 2>&1 &
says shell '^wallpaper harbor'
wait_for 'shot bare; [ "$(pixel bare 640 4)" != "$(pixel bare 640 40)" ] && [ "$(pixel bare 640 4)" != "$desktop" ]'
"$client" status > "$work/said-status" 2>&1 & item=$!
says shell '^status items: 1'

# In the middle of it, however wide the day's name beside it is.
at=1132
# Either button opens a menu that is all an item has.
"$client" pointer "$at,14" down2 up2
says status '^about to show 0'
wait_for 'differs 1150 60'
wtype -s 60000 &
"$client" pointer 640,500 down up
says status '^closed'
wait_for 'same 1150 60'

# The tick goes, and the text with it, so what is left is narrower.
"$client" pointer "$at,14" down up
wait_for 'differs 1150 60'
"$client" pointer 1150,47 down up
says status '^chosen 1'
wait_for 'same 1150 60'

kill -KILL "$item"
says shell '^status items: 0'

# One that is drawn by its application, and pressed for a panel below it.
"$client" window > "$work/said-window" 2>&1 &
wait_for 'grep -q "^window ? 300x200 at" "$log"'
"$client" status-drawn > "$work/said-drawn" 2>&1 & item=$!
says drawn '^style 28 ff[0-9a-f]*'
menus=$(grep -c '^menus of' "$work/said-shell")
red() { shot now; [ "$(pixel now "$at" 14)" = ff0000 ]; }
wait_for red
[ "$(pixel now "$at" 3)" != ff0000 ] || fail 'the drawing is not in the middle of the bar'
"$client" pointer "$at,14" down up
says drawn '^panel'
wait_for 'grep -q "^panel ? 300x200 at" "$log"'
place=$(sed -n 's/^panel ? 300x200 at \([0-9]*\)$/\1/p' "$log" | tail -n 1)
[ "$place" = 974 ] || fail "the panel is at $place, and not at the right edge"
# It is no window of the dock's, and takes no menu bar.
[ "$(grep -c '^menus of' "$work/said-shell")" = "$menus" ] || fail 'the panel changed the menu bar'
# The press that closes it does not open it again.
"$client" pointer "$at,14" down up
says drawn '^asked to close'
"$client" pointer "$at,14" down up
wait_for '[ "$(grep -c "^panel$" "$work/said-drawn")" = 2 ]'
# With Control held it is the second button's, which opens the menu.
wtype -M ctrl -s 60000 &
wait_for '"$client" pointer "$at,14" down up; grep -q "^about to show 0" "$work/said-drawn"'
wait "$item" || fail 'the application that draws failed'
[ "$(grep -c '^pressed' "$work/said-drawn")" = 2 ] || fail 'a press that closed the panel was told of'
says shell '^status items: 0'

stop
echo 'status: an item opened, chosen from and gone, over the desktop protocol'
