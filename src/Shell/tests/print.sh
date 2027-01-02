#!/usr/bin/env bash
# What someone types is printed: from an application, by the desktop portal and the
# system's dialog, as pages that are made for the paper of the printer.
# usage: print.sh <compositor> <shell> <folder of pictures> <jinx-settings> <jinx-text-edit> <jinx-print-panel>
# /usr/lib/jinx/jinx-print-pages is the one that an application starts.
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here" --lock-cgroup "$here")
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/../../Compositor/tests/common.sh"
shell=$2 pictures=$3 settings=$4 edit=$5 panel=$(realpath "$6") tests=$(realpath "$(dirname "$0")")

export HOME=$work/home XDG_CONFIG_HOME=$work/home/.config JINX_PRINT=$work/print
mkdir -p "$HOME/Desktop" "$work/state" "$work/applications"
export DBUS_SESSION_BUS_ADDRESS=unix:path=$XDG_RUNTIME_DIR/bus DBUS_SYSTEM_BUS_ADDRESS=unix:path=$work/system
dbus-daemon --session --nofork --nopidfile --address="$DBUS_SESSION_BUS_ADDRESS" > "$work/said-bus" 2>&1 &
# One that lets everyone take the names of the system's services.
dbus-daemon --session --nofork --nopidfile --address="$DBUS_SYSTEM_BUS_ADDRESS" > "$work/said-system" 2>&1 &
wait_for '[ -S "$XDG_RUNTIME_DIR/bus" ] && [ -S "$work/system" ]'
"$settings" > "$work/said-settings" 2>&1 &
wait_for 'grep -q "the desktop is" "$work/said-settings"'
for service in Nearby Printing; do python3 "$tests/printers.py" "$service" "$work/printed.pdf" > "$work/said-$service" 2>&1 & done
wait_for 'grep -q ready "$work/said-Nearby" && grep -q ready "$work/said-Printing"'
# As jinx-print-panel.socket: a program for each who asks.
python3 - "$JINX_PRINT" "$panel" > "$work/said-panel" 2>&1 <<'SOCKET' &
import socket, subprocess, sys
server = socket.socket(socket.AF_UNIX); server.bind(sys.argv[1]); server.listen()
while True: subprocess.run([sys.argv[2]], stdin=server.accept()[0])
SOCKET
STATE_DIRECTORY=$work/state "$shell" --pictures "$pictures" --wallpaper harbor --time 12:00 \
    --applications "$work/applications" --socket "$work/open" > "$work/said-shell" 2>&1 &
wait_for 'grep -q "^bar on" "$work/said-shell"'
wait_for 'shot bare; [ "$(pixel bare 640 300)" != 000000 ]'

"$edit" > "$work/said-edit" 2>&1 &
wait_for 'shot edit; ! cmp -s "$work/edit.ppm" "$work/bare.ppm"'
# More than one page of the small paper that is in the printer.
wtype "$(for line in $(seq 60); do echo "Line $line of what is typed"; done)"
wtype -M logo -k p -m logo
# It is printed by Return once the printer said what it can do, and not before.
printed() { grep -q '^printed' "$work/said-Printing"; }
wait_for 'wtype -k Return; printed'
grep -q "'Office', 'ipps://office.local:631/ipp/print', 'Untitled', 1, '', 0, 0, 1, 0, 'iso_a5_148x210mm'" "$work/said-Printing" \
    || fail "printed: $(cat "$work/said-Printing")"
[ "$(head -c 5 "$work/printed.pdf")" = %PDF- ] || fail 'what was printed is no PDF file'
cp "$work/printed.pdf" "${PRINTED:-/dev/null}"
# The printer is the one that the next starts with.
wait_for 'gdbus call --session -d io.jinx.Settings -o /io/jinx/Settings -m io.jinx.Settings.List io.jinx.Shell > "$work/said-list"; grep -q "printing.printer.*Office" "$work/said-list"'
stop
echo 'print: typed, laid out for the paper of the printer, and printed'
