#!/usr/bin/env bash
# A locked screen: nothing of the desktop is seen, typed into or pressed, only who
# may locks it, and it stays so until that says otherwise, whatever becomes of it or
# of the compositor. And the screen that is dimmed, and asked to be locked, when
# nothing is done.
# usage: lock.sh <compositor> <test client>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here" --lock-cgroup "$here")
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/common.sh"
client=$2
says() { wait_for "grep -q '$2' '$work/said-$1'"; }
color() { shot now; [ "$(pixel now "$1" "$2")" = "$3" ]; }
count() { wait_for "[ \"\$(grep -c '$1' '$log')\" = $2 ]"; }

# A window with something typed into it, and a part over all windows that wants the
# keys.
foot --app-id=one --title=One --window-size-pixels=500x400 sh -c 'cat > "$0"' "$work/heard" 2> "$work/said-one" &
wait_for 'grep -q "^window one" "$log"'
part over 3 1 200 40 0 0 0 00ff00
wait_for 'color 640 10 00ff00'
wtype before -k Return
wait_for 'grep -q before "$work/heard"'

# Locked: one color, and the keys are the lock's.
"$client" lock 102030 > "$work/said-lock" 2>&1 &
locker=$!
says lock '^locked'
wait_for 'color 640 10 102030 && color 100 100 102030 && color 1270 710 102030'
wtype secret
says lock '^keyboard'
says lock '^key '
# Not by a press where the window is, nor by the desktop's own keys.
"$client" pointer 200,200 down up
wtype -M logo -k Tab -m logo
wtype -M ctrl -k Up -m ctrl
wtype -M logo -k q -m logo
wtype after -k Return
# A window that opens meanwhile is not seen and does not get the keys either.
foot --app-id=two --title=Two sh -c 'cat > "$0"' "$work/heard-two" 2> "$work/said-two" &
wait_for 'grep -q "^window two" "$log"'
wtype late -k Return
color 640 10 102030 && color 100 100 102030 && color 640 360 102030 || fail 'the desktop is seen'
# Another is refused while there is one.
"$client" lock ff0000 > "$work/said-second" 2>&1 || true
says second '^refused'

# Killed, it leaves the screen locked and black, and nobody hears what is typed.
kill -KILL "$locker"
wait_for 'grep -q "stays locked" "$log"'
wait_for 'color 640 10 000000 && color 100 100 000000'
wtype nobody -k Return
# Another takes its place, and only that unlocks.
"$client" lock 302010 > "$work/said-third" 2>&1 &
says third '^locked'
wait_for 'color 640 360 302010'
# 22 is u, by the numbers wtype gives: those before are let go first.
press() {
    local before=() count
    for ((count = 1; count < $1; count++)); do before+=(-p "F$count"); done
    wtype "${before[@]}" -k "$2"
}
press 22 u
wait_for 'grep -q "^unlocked" "$log"'
wait_for 'color 640 10 00ff00'
if grep -qE 'secret|after|late|nobody' "$work/heard" "$work/heard-two"; then fail 'a window heard what was typed at the lock'; fi
[ "$(grep -c '^window .*closed' "$log")" = 0 ] || fail 'a window was closed from the lock'
wtype again -k Return
wait_for 'cat "$work/heard" "$work/heard-two" | grep -q again'

# Nothing done: dimmed, which ends with the next key, and then the shell is asked.
"$client" waiting 200 900 1200 > "$work/said-idle" 2>&1 &
wait_for 'grep -q "^dimmed" "$log"'
wait_for 'color 640 10 006600'
wtype -k F1
wait_for 'grep -q "^no longer dimmed" "$log"'
says idle '^lock asked'
says idle '^sleep asked'
# The keys for it.
asked=$(grep -c '^lock asked' "$work/said-idle")
wtype -M logo -M ctrl -k q -m ctrl -m logo
wait_for '[ "$(grep -c "^lock asked" "$work/said-idle")" -gt "$asked" ]'

# One that was locked as the compositor crashed comes back locked.
"$client" lock 102030 > "$work/said-fourth" 2>&1 &
says fourth '^locked'
kill -KILL "$compositor"
wait "$compositor" 2> /dev/null || true
"$1" --testing "${flags[@]}" > "$log" 2>&1 &
compositor=$!
wait_for 'grep -q "^socket" "$log"'
WAYLAND_DISPLAY=$(sed -n 's/^socket //p' "$log")
grep -q '^locked since before' "$log" || fail 'a crash unlocked the screen'
foot --app-id=three --title=Three 2> "$work/said-three" &
wait_for 'grep -q "^window three" "$log"'
wait_for 'color 640 360 000000'
stop

# Who is not the lock's process does not find it.
work=$(mktemp -d)
export XDG_RUNTIME_DIR=$work
log=$work/log
"$1" --testing --shell-cgroup "$here" --lock-cgroup /system.slice/other.service > "$log" 2>&1 &
compositor=$!
wait_for 'grep -q "^socket" "$log"'
WAYLAND_DISPLAY=$(sed -n 's/^socket //p' "$log")
if "$client" globals | grep -c ext_session_lock > /dev/null; then fail 'anyone may lock'; fi
if "$client" lock 102030 > "$work/said-other" 2>&1; then fail 'another locked the screen'; fi
stop
echo 'lock: nothing seen and nothing heard of the desktop until it was unlocked'
