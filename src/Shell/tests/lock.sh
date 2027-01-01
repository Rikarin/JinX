#!/usr/bin/env bash
# The lock screen: a program of its own over the desktop, which goes only with the
# password. (The places are those of the font.)
# usage: lock.sh <compositor> <shell> <folder of pictures>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here" --lock-cgroup "$here")
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/../../Compositor/tests/common.sh"
says() { wait_for "grep -q '$2' '$work/said-$1'"; }
never() { ! grep -q "$2" "$work/said-$1" || fail "$1 said $2"; }
count() { wait_for "[ \$(grep -c '$2' '$work/said-$1') = $3 ]"; }

dbus-daemon --session --nofork --nopidfile --address="unix:path=$work/bus" > "$work/said-bus" 2>&1 &
wait_for '[ -S "$work/bus" ]'
# Its own, whatever there is on this machine.
export DBUS_SESSION_BUS_ADDRESS=unix:path=$work/bus DBUS_SYSTEM_BUS_ADDRESS=unix:path=$work/bus
python3 "$(dirname "$0")/login.py" > "$work/said-service" 2>&1 &
says service '^serves'
# By the keys' numbers, as in login.sh.
press() {
    local before=() count
    for ((count = 1; count < $1; count++)); do before+=(-p "F$count"); done
    wtype "${before[@]}" -k "$2"
}

"$2" --pictures "$3" --wallpaper harbor --time 12:00 > "$work/said-shell" 2>&1 &
says shell '^one can log out'
says shell '^bar on'
# The keys ask for it, and the shell has the service do it.
wtype -M logo -M ctrl -k q -m ctrl -m logo
says service '^asked Lock'

lock() { "$2" --lock --pictures "$3" --wallpaper harbor --time 12:00 > "$work/said-$1" 2>&1 & }
lock first "$2" "$3"
locker=$!
says first '^locked$'
says service '^asked People'
wtype -p x wrong
press 28 Return
says first '^the password was wrong'
says service '^asked Unlock wrong$'
never first '^unlocked'
# It crashes, and another is in its place.
kill -KILL "$locker"
wait_for 'grep -q "stays locked" "$log"'
lock second "$2" "$3"
locker=$!
says second '^locked$'
wtype -p x secret
press 28 Return
says second '^unlocked'
wait "$locker" || fail 'unlocked, it did not end well'
wait_for 'grep -q "^unlocked" "$log"'
stop
echo 'lock: gone with the password, and with nothing else'
