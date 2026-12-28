#!/usr/bin/env bash
# The shell in the compositor: a wallpaper on each screen, also on one that is
# plugged in; no harm to a window when it dies; and none where it is not the
# shell.
# usage: shell.sh <compositor> <shell> <folder of pictures>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here")
# shellcheck source=src/compositor/tests/common.sh
. "$(dirname "$0")/../../compositor/tests/common.sh"

shell=("$2" --pictures "$3")
# <file> <what it says>
says() { wait_for "grep -q '$2' '$work/said-$1'"; }

foot --app-id=one --window-size-pixels=300x200 sh -c 'read line' 2> "$work/said-one" &
wait_for 'grep -q "^window one" "$log"'
"${shell[@]}" --wallpaper harbor --time 12:00 > "$work/said-noon" & first=$!
says noon '^wallpaper harbor of 12:00 on HEADLESS-1 1280x720'
shot noon
noon=$(pixel noon 1270 700)
[ "$noon" != "$desktop" ] || fail 'the wallpaper is not on the screen'
window=$(pixel noon 200 150)

kill -USR1 "$compositor"
says noon '^wallpaper harbor of 12:00 on HEADLESS-2 640x480'
kill -USR2 "$compositor"
wait_for 'grep -q "gone$" "$log"'
kill -USR1 "$compositor"
wait_for '[ "$(grep -c " 640x480$" "$work/said-noon")" = 2 ]'
kill -USR2 "$compositor"

kill -KILL "$first"
wait_for 'shot died; [ "$(pixel died 1270 700)" = "$desktop" ]'
[ "$(pixel died 200 150)" = "$window" ] || fail 'the window went with the shell'
"${shell[@]}" --wallpaper harbor --time 0:30 > "$work/said-night" &
says night '^wallpaper harbor of 00:30 on HEADLESS-1 1280x720'
shot night
[ "$(pixel night 1270 700)" != "$noon" ] || fail 'the night looks like the day'
[ "$(pixel night 200 150)" = "$window" ] || fail 'the wallpaper is over the window'
wtype -k Return
wait_for 'grep -q "^window closed, 0 left" "$log"'

# One that is not the shell gets no part of the desktop.
name=other
"$1" --socket $name --testing > "$work/log-other" 2>&1 & other=$!
wait_for 'grep -q "^socket" "$work/log-other"'
WAYLAND_DISPLAY=$name "${shell[@]}" > "$work/said-impostor" &
says impostor '^no wallpaper on .*no layers for this program'
kill "$other"
wait "$other" || fail 'the other compositor failed'
says impostor '^the session has ended'

stop
echo 'shell: a wallpaper on each screen, by the time of day, and no harm when it dies'
