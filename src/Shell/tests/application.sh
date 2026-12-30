#!/usr/bin/env bash
# What every application has in the bar, without making it: a menu under its
# name, which hides it and says what it is, Window, which puts its windows
# elsewhere, and Help, which finds what its menus have.
# usage: application.sh <compositor> <shell> <folder of pictures> <compositor's test client>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here")
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/../../Compositor/tests/common.sh"
client=$4
says() { wait_for "grep -q '$2' '$work/said-$1'"; }
logs() { wait_for "[ \"\$(grep -c '$1' '$log')\" = $2 ]"; }
differs() { shot now; [ "$(pixel now "$1" "$2")" != "$(pixel bare "$1" "$2")" ]; }
same() { shot now; [ "$(pixel now "$1" "$2")" = "$(pixel bare "$1" "$2")" ]; }
# Chooses from the menu under its name, by how far down. (The places are those of
# the font.)
choose() {
    "$client" pointer 70,14 down up
    wait_for 'differs 60 100'
    "$client" pointer "90,$1" down up
}

"$2" --pictures "$3" --wallpaper harbor --time 12:00 > "$work/said-shell" 2>&1 &
says shell '^wallpaper harbor'
"$client" lazy > "$work/said-lazy" 2>&1 & lazy=$!
says shell '^menus of test.lazy: 1$'
wait_for 'shot bare; [ "$(pixel bare 640 4)" != "$(pixel bare 640 40)" ] && [ "$(pixel bare 640 4)" != "$desktop" ]'

# What it is, in the middle of the screen, until Escape or a press beside it.
for way in key press; do
    choose 47
    wait_for 'differs 640 230'
    if [ "$way" = key ]; then wtype -k Escape; else "$client" pointer 1000,600 down up; fi
    wait_for 'same 640 230'
done

# Hidden from its menu. The bar has none for it then, until it is back.
choose 78
logs '^window test.lazy hidden$' 1
wait_for "[ \"\$(tail -n 1 '$work/said-shell')\" = 'menus of the desktop: 0' ]"
"$client" ask all ''
logs '^window test.lazy shown again$' 1
wait_for "[ \"\$(tail -n 1 '$work/said-shell')\" = 'menus of test.lazy: 1' ]"

# The whole screen, from its menu, and back from there with the pointer at the
# edge for the bar to come.
choose 153
logs '^window test.lazy full-screen$' 1
"$client" pointer 640,300 640,0
logs '^part bar revealed$' 1
choose 153
wait_for 'same 60 100 && same 640 4'

# Where its window goes, from the Window menu.
window() {
    "$client" pointer 157,14 down up
    wait_for 'differs 240 60'
    "$client" pointer "180,$1" down up
}

window 95
logs '^window test.lazy zoomed$' 1
window 95
logs '^window test.lazy unzoomed$' 1
window 120
logs '^window test.lazy centered' 1
window 47
logs '^window test.lazy minimized$' 1
"$client" ask activate 1
logs '^window test.lazy out of the dock$' 1

# Help asks for what is still to be filled in, and finds it. (The first key of a
# wtype has the number that Escape has on a keyboard: the x, which is let go
# without having been pressed.)
"$client" pointer 226,14 down up
says lazy '^about to show 1'
says shell '^menus of test.lazy: 3$'
wait_for 'differs 319 50'
cp "$work/now.ppm" "$work/empty.ppm"
wtype -p x new
# It has grown over its own shadow.
wait_for 'shot now; [ "$(pixel now 319 85)" != "$(pixel empty 319 85)" ]'
"$client" pointer 249,79 down up
says lazy '^chosen 2'

# Quit asks its windows to close.
choose 184
says lazy '^asked to close'
kill "$lazy"
stop
echo 'application: described, hidden, searched and quit from the bar'
