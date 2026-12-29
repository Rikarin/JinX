#!/usr/bin/env bash
# The applications to go to are shown while Command is held down after Tab, and
# one of them is gone to by a press as well.
# usage: switch.sh <compositor> <shell> <folder of pictures> <compositor's test client>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here")
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/../../Compositor/tests/common.sh"
client=$4
last_said() { wait_for "[ \"\$(grep '^$1' '$work/said-shell' | tail -n 1)\" = '$2' ]"; }
"$2" --pictures "$3" --time 12:00 > "$work/said-shell" 2>&1 &
wait_for "grep -q '^bar on' '$work/said-shell'"
for name in one two three; do
    foot --app-id="org.$name" --window-size-pixels=300x200 sh -c 'read line' 2> "$work/said-$name" &
    last_said 'menus of' "menus of org.$name: 0"
done
wait_for 'shot bare; [ "$(pixel bare 640 4)" != "$desktop" ]'
# In the middle of the screen, the second of three tiles that are 104 wide.
differs() { shot now; [ "$(pixel now "$1" "$2")" != "$(pixel bare "$1" "$2")" ]; }
same() { shot now; [ "$(pixel now "$1" "$2")" = "$(pixel bare "$1" "$2")" ]; }

for way in keys press escape; do
    wtype -M logo -k Tab -s 60000 & held=$!
    wait_for "grep -q '^to go to 2 of Three, Two, One' '$work/said-shell'"
    wait_for 'differs 640 350'
    case $way in
        keys)
            kill "$held"
            wtype -M logo -k Tab -m logo
            last_said 'menus of' 'menus of org.two: 0'
            wtype -M logo -k Tab -m logo
            ;;
        # The first one; the second is where the pointer may lie.
        press)
            "$client" pointer 740,350 742,350
            last_said 'to go to' 'to go to 3 of Three, Two, One'
            "$client" pointer 742,350 down up
            last_said 'menus of' 'menus of org.one: 0'
            wtype -M logo -k Tab -m logo
            kill "$held"
            ;;
        escape) kill "$held" ;;
    esac
    last_said 'menus of' 'menus of org.three: 0'
    wait_for 'same 640 420'
done
stop
echo 'switch: the applications to go to are shown, and gone to'
