#!/usr/bin/env bash
# A program that is not ours has the system's own dialog for files: one of GTK saves a
# file by it and opens that again.
# usage: others.sh <compositor> <jinx-settings> <jinx-picker>
set -euo pipefail
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/../../Compositor/tests/common.sh"
settings=$2 picker=$(realpath "$3") tests=$(realpath "$(dirname "$0")")
export HOME=$work/home JINX_PICK=$work/pick DBUS_SESSION_BUS_ADDRESS=unix:path=$XDG_RUNTIME_DIR/bus
export GSK_RENDERER=cairo GTK_A11Y=none GSETTINGS_BACKEND=memory
mkdir -p "$HOME/Papers"
dbus-daemon --session --nofork --nopidfile --address="$DBUS_SESSION_BUS_ADDRESS" > "$work/said-bus" 2>&1 &
wait_for '[ -S "$XDG_RUNTIME_DIR/bus" ]'
"$settings" > "$work/said-settings" 2>&1 &
wait_for 'grep -q "the desktop is" "$work/said-settings"'
# As jinx-picker.socket: a program for each who asks.
python3 - "$JINX_PICK" "$picker" > "$work/said-picker" 2>&1 <<'SOCKET' &
import socket, subprocess, sys
server = socket.socket(socket.AF_UNIX); server.bind(sys.argv[1]); server.listen()
while True:
    asked = server.accept()[0]
    print('asked', flush=True)
    subprocess.run([sys.argv[2]], stdin=asked)
    asked.close()
SOCKET
wait_for '[ -S "$JINX_PICK" ]'

# What src/Sandbox tells an application.
GTK_USE_PORTAL=1 GDK_DEBUG=portals python3 "$tests/gtk-opener.py" "$HOME/Papers" > "$work/said-gtk" 2>&1 &
asked() { [ "$(grep -c '^asked' "$work/said-picker")" = "$1" ]; }
wait_for 'asked 1'
# By Return the name that is there is taken, once the window is.
wait_for 'wtype -k Return; grep -q "^saved\|failed" "$work/said-gtk"'
grep -qxF "saved $HOME/Papers/from gtk.txt" "$work/said-gtk" || fail 'it did not save where it was told'
wait_for 'asked 2'
wait_for 'wtype -k Down; shot opening; wtype -k Return; grep -q "^opened\|failed" "$work/said-gtk"'
grep -qxF "opened $HOME/Papers/from gtk.txt from GTK" "$work/said-gtk" || fail 'it did not open what was chosen'
cp "$work/opening.ppm" "${SHOWN:-/dev/null}"
stop
echo 'others: GTK saved and opened by the dialog of the system'
