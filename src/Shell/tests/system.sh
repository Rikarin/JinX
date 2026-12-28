#!/usr/bin/env bash
# The system's menu: a restart that waits for what is open, an application that
# is ended, and one that was opened before. (The places are those of the font.)
# usage: system.sh <compositor> <shell> <folder of pictures> <compositor's test client>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here")
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/../../Compositor/tests/common.sh"
client=$4
says() { wait_for "grep -q '$2' '$work/said-$1'"; }
differs() { shot now; [ "$(pixel now "$1" "$2")" != "$(pixel bare "$1" "$2")" ]; }
same() { shot now; [ "$(pixel now "$1" "$2")" = "$(pixel bare "$1" "$2")" ]; }
open() { foot --app-id="$1" --title="$2" --window-size-pixels=300x200 2> "$work/said-$1" & }

# What systemd has at a socket, without doing it.
mkdir "$work/power"
python3 -c '
import socket, sys
listener = socket.socket(socket.AF_UNIX)
listener.bind(sys.argv[1] + "/power/reboot")
listener.listen()
while listener.accept():
    print("asked", flush=True)
' "$work" > "$work/said-reboot" 2>&1 &
wait_for '[ -S "$work/power/reboot" ]'

"$2" --pictures "$3" --wallpaper harbor --time 12:00 --power "$work/power" > "$work/said-shell" 2>&1 &
says shell '^wallpaper harbor'
# A desktop with a keyboard, which is asked for its keys.
wtype -s 60000 &
wait_for 'shot bare; [ "$(pixel bare 640 4)" != "$(pixel bare 640 40)" ] && [ "$(pixel bare 640 4)" != "$desktop" ]'

# Chooses from the menu by how far down.
choose() {
    "$client" pointer 20,14 down up
    wait_for 'differs 60 100'
    "$client" pointer "60,$1" down up
}

# Restart. What is open is asked to close, and only then is there a restart.
open one First
says shell '^menus of one'
wait_for 'shot bare; [ "$(pixel bare 640 4)" != "$desktop" ]'
choose 215
wait_for 'differs 700 296'
! grep -q asked "$work/said-reboot" || fail 'restarted without a question'
"$client" pointer 694,302 down up
says reboot '^asked'
grep -q '^window closed' "$log" || fail 'restarted with a window open'
says shell '^asked for reboot$'

# One that does not answer is ended, after a question. The list is there again
# then, until it is closed.
wait_for 'same 700 296'
open stuck Stuck
stuck=$!
says shell '^menus of stuck'
kill -STOP "$stuck"
choose 162
wait_for 'differs 772 572'
"$client" pointer 772,579 down up
wait_for 'same 772 572 && differs 700 296'
kill -0 "$stuck" || fail 'ended without a question'
"$client" pointer 694,302 down up
wait_for "! kill -0 $stuck 2> /dev/null"
wait_for 'differs 640 590'
"$client" pointer 467,225 down up
wait_for 'same 640 590'

# The keys for it open the list as well.
wtype -M logo -M alt -k Escape -m alt -m logo
wait_for 'differs 640 590'
"$client" pointer 467,225 down up
wait_for 'same 640 590'
stop
echo 'system: restarted once all was closed, and ended what did not answer'
