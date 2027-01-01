#!/usr/bin/env bash
# A status item of an application's beside the clock: its menu opens, is chosen
# from, and it goes with its application. (The places are those of the font.)
# usage: status.sh <compositor> <shell> <folder of pictures> <compositor's test client> <jinx-settings>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here")
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/../../Compositor/tests/common.sh"
# shellcheck source=src/Shell/tests/bus.sh
. "$(dirname "$0")/bus.sh"
client=$4
says() { wait_for "grep -q '$2' '$work/said-$1'"; }
differs() { shot now; [ "$(pixel now "$1" "$2")" != "$(pixel bare "$1" "$2")" ]; }
same() { shot now; [ "$(pixel now "$1" "$2")" = "$(pixel bare "$1" "$2")" ]; }

shell_program=$2 pictures=$3
mkdir "$work/state"
start_settings "$5"
run() {
    STATE_DIRECTORY=$work/state "$shell_program" --pictures "$pictures" --wallpaper harbor --time 12:00 >> "$work/said-shell" 2>&1 &
    shell=$!
}
run
says shell '^wallpaper harbor'
wait_for 'shot bare; [ "$(pixel bare 640 4)" != "$(pixel bare 640 40)" ] && [ "$(pixel bare 640 4)" != "$desktop" ]'
"$client" status > "$work/said-status" 2>&1 & item=$!
says shell '^status items: 1'

# On it, beside a clock that says Tue 29 Dec 12:00 whatever the day is (--time).
at=1100
# Either button opens a menu that is all an item has.
"$client" pointer "$at,14" down2 up2
says status '^about to show 0'
wait_for 'differs 1118 60'
wtype -s 60000 &
"$client" pointer 640,500 down up
says status '^closed'
wait_for 'same 1118 60'

# The tick goes, and the text with it, so what is left is narrower.
"$client" pointer "$at,14" down up
wait_for 'differs 1118 60'
"$client" pointer 1118,47 down up
says status '^chosen 1'
wait_for 'same 1118 60'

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

# With Command held an item is moved, and not pressed. It stays there in the next
# shell, whichever comes first.
red_at() { shot now; od -An -v -tx1 -w3 -j $((16 + 14 * 1280 * 3)) -N 3840 "$work/now.ppm" | awk '$1 $2 $3 == "ff0000" && !at { at = NR } END { if (at) print at }'; }
"$client" status-drawn > "$work/said-drawn" 2>&1 & item=$!
wait_for '[ -n "$(red_at)" ]'
first=$(red_at)
"$client" status > "$work/said-status" 2>&1 & other=$!
says shell '^status items: 2'
[ "$(red_at)" = "$first" ] || fail 'one that comes moves the others'
# Until the key is heard of, this only opens the menu of the other and closes it.
wtype -M logo -s 60000 &
wait_for '"$client" pointer "$((first - 30)),14" down "$((first + 60)),14" up 640,300; [ "$(red_at)" -lt "$first" ]'
moved=$(red_at)
wait_for '[ "$("$settings" read io.jinx.Shell menu-bar.order | wc -l)" = 2 ]'
"$client" pointer "$((moved + 5)),14" down up 640,300
kill "$shell"
wait "$shell" 2> /dev/null || true
run
wait_for '[ "$(red_at)" = "$moved" ]'
! grep -q '^pressed' "$work/said-drawn" || fail 'what is moved was pressed'
kill -KILL "$item" "$other"

stop
echo 'status: an item opened, chosen from, moved and gone, over the desktop protocol'
