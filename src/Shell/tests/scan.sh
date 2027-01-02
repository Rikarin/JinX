#!/usr/bin/env bash
# Pages are scanned: from a scanner that is found on the network and asked by HTTP, into
# the application's window.
# usage: scan.sh <compositor> <shell> <folder of pictures> <jinx-scanner>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here" --lock-cgroup "$here")
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/../../Compositor/tests/common.sh"
shell=$2 pictures=$3 scanner=$4 tests=$(realpath "$(dirname "$0")")

export HOME=$work/home XDG_CONFIG_HOME=$work/home/.config
mkdir -p "$HOME/Desktop" "$work/state" "$work/applications"
export DBUS_SESSION_BUS_ADDRESS=unix:path=$XDG_RUNTIME_DIR/bus DBUS_SYSTEM_BUS_ADDRESS=unix:path=$work/system
for address in "$DBUS_SESSION_BUS_ADDRESS" "$DBUS_SYSTEM_BUS_ADDRESS"; do
    dbus-daemon --session --nofork --nopidfile --address="$address" >> "$work/said-bus" 2>&1 &
done
wait_for '[ -S "$XDG_RUNTIME_DIR/bus" ] && [ -S "$work/system" ]'
python3 "$tests/printers.py" Nearby "$work/none" > "$work/said-Nearby" 2>&1 &
python3 "$tests/scanner.py" 8631 "$tests/page.jpg" "$tests/page.jpg" > "$work/said-device" 2>&1 &
wait_for 'grep -q ready "$work/said-Nearby" && grep -q ready "$work/said-device"'
STATE_DIRECTORY=$work/state "$shell" --pictures "$pictures" --wallpaper harbor --time 12:00 \
    --applications "$work/applications" --socket "$work/open" > "$work/said-shell" 2>&1 &
wait_for 'grep -q "^bar on" "$work/said-shell"'
wait_for 'shot bare; [ "$(pixel bare 640 300)" != 000000 ]'

"$scanner" > "$work/said-scanner" 2>&1 &
wait_for 'shot open; ! cmp -s "$work/open.ppm" "$work/bare.ppm"'
# It scans once the scanner has said what it can do, and not before.
wait_for 'wtype -M logo -k n -m logo; grep -q "^asked" "$work/said-device"'
wait_for 'grep -q "^no more" "$work/said-device"'
for part in '<pwg:InputSource>Platen<' '<scan:ColorMode>RGB24<' '<scan:XResolution>300<' '<pwg:Width>2480<'; do
    grep -q "$part" "$work/said-device" || fail "asked: $(cat "$work/said-device")"
done
# The page has a large part in red, which nothing else on the screen has.
red() { shot seen; python3 -c '
import sys
data = open(sys.argv[1], "rb").read()
pixels = data[-(1280 * 720 * 3):]
sys.exit(0 if sum(pixels[at] > 200 and pixels[at + 1] < 40 and pixels[at + 2] < 40 for at in range(0, len(pixels), 3)) > 2000 else 1)' "$work/seen.ppm"; }
wait_for red
[ -z "${SHOWN:-}" ] || cp "$work/seen.ppm" "$SHOWN"
stop
echo 'scan: found, asked and seen'
