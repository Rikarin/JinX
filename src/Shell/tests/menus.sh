#!/usr/bin/env bash
# The bar at the top: it keeps its room, shows the menus of the active
# application, which fill themselves in as they open; and Escape or a press
# beside a menu closes it.
# usage: menus.sh <compositor> <shell> <folder of pictures> <compositor's test client>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here")
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/../../Compositor/tests/common.sh"
client=$4
says() { wait_for "grep -q '$2' '$work/said-$1'"; }
# <file> <pattern> <how often>
times() { wait_for "[ \"\$(grep -c '$2' '$work/said-$1')\" = $3 ]"; }
# The system's menu is below its logo while it is open.
opened() { wait_for "shot menu; [ \"\$(pixel menu 60 100)\" != $bare ]"; }
# So is the application's; only then does the bar reach over the screen, and
# get what is pressed there.
its_opened() { wait_for "shot menu; [ \"\$(pixel menu 220 60)\" != $its_bare ]"; }

"$2" --pictures "$3" --wallpaper harbor --time 12:00 > "$work/said-shell" 2>&1 &
says shell '^bar on HEADLESS-1'
says shell '^wallpaper harbor'
wait_for 'shot bare; [ "$(pixel bare 640 4)" != "$(pixel bare 640 40)" ] && [ "$(pixel bare 640 4)" != "$desktop" ]'
bare=$(pixel bare 60 100) its_bare=$(pixel bare 220 60)

"$client" lazy > "$work/said-lazy" 2>&1 & lazy=$!
says shell '^menus of test.lazy: 1$'

# From the system's menu to the application's, and to its first item. What is
# not under a menu stays as it was. (The names' places are those of the font.)
"$client" pointer 25,14 down up
opened
# Its name is marked under the pointer too, not only once that has left.
wait_for 'shot menu; [ "$(pixel menu 14 14)" != "$(pixel bare 14 14)" ]'
cp "$work/menu.ppm" "$work/alone.ppm"
[ "$(pixel menu 900 600)" = "$(pixel bare 900 600)" ] || fail 'the bar hides the screen while a menu is open'
"$client" pointer 114,14
says lazy '^about to show 1'
says shell '^menus of test.lazy: 3$'
its_opened
"$client" pointer 125,47 down up
says lazy '^chosen 2'
times lazy '^closed' 1

# Dismissed with Escape, and with a press beside it.
for time in 2 3; do
    "$client" pointer 114,14 down up
    times lazy '^about to show 1' "$time"
    its_opened
    if [ "$time" = 2 ]; then
        wtype -k Escape
    else
        "$client" pointer 900,600 down up
    fi
    times lazy '^closed' "$time"
done
wait "$lazy" || fail 'the application failed'
says shell '^menus of the desktop: 0$'

# The room below the bar is a window's again: a click there is not the bar's.
"$client" window > "$work/said-window" 2>&1 &
says window '^drawn 300x200'
wait_for 'grep -q "^window ? 300x200 at" "$log"'
# As far from the left as from the bar.
at=$(sed -n 's/^window ? 300x200 at \([0-9]*\)$/\1/p' "$log" | tail -n 1)
# Behind an open menu it is blurred at once: its red is seen beyond its edge,
# where there was none with no window there.
redness() { local rgb; rgb=$(pixel "$1" "$((at - 4))" 151); echo $((16#${rgb:0:2} - 16#${rgb:2:2})); }
"$client" pointer 25,14 down up
wait_for 'shot menu; [ "$(redness menu)" -gt $(($(redness alone) + 30)) ]'
"$client" pointer 900,600 down up
wait_for 'shot now; [ "$(pixel now 60 60)" = "$(pixel bare 60 60)" ]'
"$client" pointer "$((at + 100)),$((at + 28 + 100))" down up
says window '^at 100,100'
says window '^button 272 0'
"$client" pointer "$((at + 14)),$((at + 28 + 14))" down up
says window '^activated'

# The bar has the keyboard for its menu, and the window again after that.
"$client" pointer 25,14 down up
wait_for 'shot now; [ "$(pixel now 60 60)" != "$(pixel bare 60 60)" ]'
"$client" pointer 900,600 down up
wait_for 'shot now; [ "$(pixel now 60 60)" = "$(pixel bare 60 60)" ]'
foot --app-id=typed --window-size-pixels=300x200 sh -c 'read line; echo "$line" > "$0"' "$work/typed" 2> "$work/said-typed" &
says shell '^menus of typed'
"$client" pointer 25,14 down up
wait_for 'shot now; [ "$(pixel now 60 60)" != "$(pixel bare 60 60)" ]'
wtype -k Escape
wait_for 'shot now; [ "$(pixel now 60 60)" = "$(pixel bare 60 60)" ]'
wtype -p x hello -k Return
wait_for '[ "$(cat "$work/typed" 2> /dev/null)" = hello ]'

# Without the pointer: Control-F2 opens the first menu, the arrows go on to the
# application's, and Return chooses there. Its window has the keyboard again.
rm "$work/typed"
foot --app-id=typed --window-size-pixels=300x200 sh -c 'read line; echo "$line" > "$0"' "$work/typed" 2> "$work/said-typed" &
times shell '^menus of typed' 2
wtype -M ctrl -k F2 -m ctrl
wait_for 'shot now; [ "$(pixel now 60 60)" != "$(pixel bare 60 60)" ]'
wtype -M ctrl -k F2 -m ctrl
wait_for 'shot now; [ "$(pixel now 60 60)" = "$(pixel bare 60 60)" ]'
"$client" lazy > "$work/said-lazy" 2>&1 & lazy=$!
times shell '^menus of test.lazy: 1$' 2
wtype -M ctrl -k F2 -m ctrl
opened
wtype -k Right -k Right
says lazy '^about to show 1'
its_opened
wtype -k Down -k Return
says lazy '^chosen 2'
times lazy '^closed' 1
kill "$lazy"

stop
echo 'menus: opened, chosen from and closed, over the desktop protocol'
