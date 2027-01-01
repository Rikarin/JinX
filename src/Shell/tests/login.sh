#!/usr/bin/env bash
# The login window, which lets in whoever the login service does; and logging out,
# for which everything that is open is asked to close first. (The places are those of
# the font.)
# usage: login.sh <compositor> <shell> <folder of pictures> <compositor's test client>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here")
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/../../Compositor/tests/common.sh"
client=$4
says() { wait_for "grep -q '$2' '$work/said-$1'"; }
differs() { shot now; [ "$(pixel now "$1" "$2")" != "$(pixel bare "$1" "$2")" ]; }
never() { ! grep -q "$2" "$work/said-$1" || fail "$1 said $2"; }
count() { wait_for "[ \$(grep -c '$2' '$work/said-$1') = $3 ]"; }

dbus-daemon --session --nofork --nopidfile --address="unix:path=$work/bus" > "$work/said-bus" 2>&1 &
wait_for '[ -S "$work/bus" ]'
# Its own, whatever there is on this machine.
export DBUS_SESSION_BUS_ADDRESS=unix:path=$work/bus DBUS_SYSTEM_BUS_ADDRESS=unix:path=$work/bus
python3 "$(dirname "$0")/login.py" > "$work/said-service" 2>&1 &
says service '^serves'

# The shell goes by the keys' numbers, and wtype numbers them in the order they
# come: 28 is Return. So others are let go first, to have the right one.
press() {
    local before=() count
    for ((count = 1; count < $1; count++)); do before+=(-p "F$count"); done
    wtype "${before[@]}" -k "$2"
}

# The window. Whoever is first is chosen, and the password is theirs.
"$2" --login --pictures "$3" --wallpaper harbor --time 12:00 > "$work/said-window" 2>&1 &
window=$!
says window '^2 may log in'
wtype -s 60000 &
wtype -p x wrong
press 28 Return
says window '^the password was wrong'
says service '^asked LogIn ada wrong$'
never window '^logged in'
wtype -p x secret
press 28 Return
says window '^logged in'
says service '^asked LogIn ada secret$'
kill "$window"

# Where nobody has an account it asks for the first, and Return goes from one field
# to the next. (On a bus of its own, where the service knows of nobody.)
dbus-daemon --session --nofork --nopidfile --address="unix:path=$work/new" > "$work/said-newbus" 2>&1 &
wait_for '[ -S "$work/new" ]'
DBUS_SYSTEM_BUS_ADDRESS=unix:path=$work/new DBUS_SESSION_BUS_ADDRESS=unix:path=$work/new python3 "$(dirname "$0")/login.py" new > "$work/said-first" 2>&1 &
says first '^serves'
DBUS_SYSTEM_BUS_ADDRESS=unix:path=$work/new "$2" --login --pictures "$3" --wallpaper harbor --time 12:00 > "$work/said-welcome" 2>&1 &
window=$!
says welcome '^0 may log in'
if [ -n "${PICTURE:-}" ]; then sleep 1; grim "$PICTURE-first.png"; fi
for word in Ada secret sacred secret; do
    wtype -p x "$word"
    press 28 Return
done
says welcome '^logged in'
says first '^asked CreateFirst ada Ada secret$'
kill "$window"

# A desktop. The keys ask, and with what is open closed, one is logged out.
"$2" --pictures "$3" --wallpaper harbor --time 12:00 > "$work/said-shell" 2>&1 &
count service '^asked People' 2
says shell '^bar on'
says shell '^one can log out'
foot --app-id=one --title=First --window-size-pixels=300x200 2> "$work/said-one" &
says shell '^menus of one'
wait_for 'shot bare; [ "$(pixel bare 640 4)" != "$desktop" ]'
wtype -M logo -M shift -k q -m shift -m logo
says shell '^asks whether to log out'
wait_for 'differs 700 296'
never service '^asked LogOut'
"$client" pointer 694,302 down up
says service '^asked LogOut'
grep -q '^window closed' "$log" || fail 'logged out with a window open'
stop
echo 'login: let in whose password it was, and logged out once all was closed'
