#!/usr/bin/env bash
# An application, closed in, with a bus and the settings of a session behind its
# gate: it finds its own, is refused the rest, which is in the log, and gets a file
# once the user chose it. Where namespaces can be made, as escape.sh says.
# usage: gate.sh <jinx-gate> <jinx-confine> <jinx-settings>
set -euo pipefail
gate=$(realpath "$1") confine=$(realpath "$2") settings=$(realpath "$3") here=$(dirname "$(realpath "$0")")
[ "$(id -u)" != 0 ] || { echo 'gate.sh: not as root' >&2; exit 2; }
work=$(mktemp -d)
trap 'kill $(jobs -p) 2> /dev/null || true; wait; rm -rf "$work"' EXIT
fail() { echo "gate.sh: $1" >&2; tail -n +1 "$work"/said-* >&2; exit 1; }
wait_for() {
    for _ in $(seq 200); do
        if eval "$1"; then return; fi
        sleep 0.05
    done
    fail "waited 10 s for: $1"
}

mkdir -p "$work/home/Documents" "$work/run"
chmod 700 "$work/run"
echo 'the chosen' > "$work/home/Documents/chosen file.txt"
echo 'the given' > "$work/home/Documents/given.txt"
export HOME=$work/home XDG_RUNTIME_DIR=$work/run DBUS_SESSION_BUS_ADDRESS=unix:path=$work/run/bus
dbus-daemon --session --nofork --nopidfile --address="$DBUS_SESSION_BUS_ADDRESS" 2> "$work/said-bus" &
wait_for '[ -S "$work/run/bus" ]'
JINX_PICK=$work/run/pick "$settings" > "$work/said-settings" 2>&1 &
wait_for 'grep -q "the desktop is" "$work/said-settings"'
# The compositor, and the user, who takes the one file.
python3 - "$work" <<'PYTHON' > "$work/said-user" 2>&1 &
import json, socket, sys
work = sys.argv[1]
window = socket.socket(socket.AF_UNIX); window.bind(work + '/run/wayland-0'); window.listen()
pick = socket.socket(socket.AF_UNIX); pick.bind(work + '/run/pick'); pick.listen()
print('ready', flush=True)
while True:
    asked = pick.accept()[0]
    asked.makefile().readline()
    asked.sendall((json.dumps({'urls': ['file://' + work + '/home/Documents/chosen%20file.txt']}) + '\n').encode())
    asked.close()
PYTHON
wait_for 'grep -q ready "$work/said-user"'

app=io.jinx.Trial data=$work/home/Library/Containers/io.jinx.Trial
mkdir -p "$data"
cp "$here/app.py" "$data/"
status=0
JINX_CONFINE=$confine timeout 30 "$gate" --app "$app" -- "$(realpath "$(command -v python3)")" "$data/app.py" "in=$work" "$app" "$work/home/Documents/given.txt" \
    > "$work/said-app" 2>&1 < /dev/null || status=$?
[ "$status" = 3 ] || fail "it ended with $status"
has() { grep -qxF -- "$1" "$work/said-app" || fail "it did not say: $1"; }
has 'negotiated OK ERROR'
has 'hello answered'
has 'its-settings answered'
has 'the-desktops answered'
has 'anothers refused'
has 'dark answered'
has 'systemd refused'
has 'names refused'
has 'not there before'
has 'chosen the chosen'
has 'opened with the given'
has "$app: refused: List of the settings of io.jinx.Files"
has "$app: refused: org.freedesktop.systemd1 org.freedesktop.systemd1.Manager.ListUnits"
[ "$(stat -c %a "$work/home/Library" "$data" | sort -u)" = 700 ] || fail 'others can look into them'
[ -z "$(ls "$work/run/jinx-gates")" ] || fail 'its gate is left behind'
echo 'gate.sh: passed'
