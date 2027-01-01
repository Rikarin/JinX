#!/usr/bin/env bash
# The shell writes on the overview what is there, and takes no press from it.
# usage: overview.sh <compositor> <shell> <folder of pictures> <compositor's test client>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here")
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/../../Compositor/tests/common.sh"
client=$4
"$2" --pictures "$3" --time 12:00 > "$work/said-shell" 2>&1 &
wait_for "grep -q '^bar on' '$work/said-shell'"
foot --app-id=org.one --title=one --window-size-pixels=500x300 -o locked-title=yes sh -c 'read line' 2> "$work/said-one" &
wait_for 'grep -q "^window org.one" "$log"'
"$client" labels > "$work/said-labels" 2>&1 &
# <which> <index>: a number of the place of the last label of that kind.
at() { grep "^label $1 " "$work/said-labels" | tail -n 1 | tr ' ,x' '   ' | cut -d' ' -f"$2"; }
# Whether there is anything as white as a sign or a name within so many pixels
# around a place.
white() {
    shot now
    for dy in -4 -2 0 2 4; do
        for dx in $(seq -"$3" "$3"); do
            [ "$(pixel now $(($1 + dx)) $(($2 + dy)))" != ffffff ] || return 0
        done
    done
    return 1
}

wtype -M ctrl -k Up -m ctrl
wait_for 'grep -q "^label 3" "$work/said-labels"'
x=$(at 3 3) y=$(at 3 4)
wait_for "white $((x + 18)) $((y + 18)) 3"
# The name of the desktop is below it.
wait_for "white $(($(at 1 3) + $(at 1 5) / 2)) $(($(at 1 4) + $(at 1 6) + 16)) 40"
# The sign is no button of the shell's: the press is the compositor's.
"$client" pointer $((x + 18)),$((y + 18)) down up
wait_for 'grep -qx "desktop 2 made" "$log"'
wait_for 'grep -q "^label 1 .* Desktop 2$" "$work/said-labels"'
wtype -k Escape
wait_for 'grep -q "^no overview" "$work/said-labels"'
wait_for "! white $((x + 18)) $((y + 18)) 3"
stop
echo 'overview: what is there has its name, and the signs are where the presses go'
