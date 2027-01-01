#!/usr/bin/env bash
# An application is called what its bundle says: one whose identifier says nothing of
# its name looks in the bar as one does that is called so by its identifier.
# usage: names.sh <compositor> <shell> <folder of pictures>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here")
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/../../Compositor/tests/common.sh"
# The bar's rows, as far as the menus there go.
bar() { shot "$1"; head -c $((16 + 1280 * 3 * 28)) "$work/$1.ppm" | python3 -c '
import sys
rows = sys.stdin.buffer.read()[16:]
sys.stdout.buffer.write(b"".join(rows[at * 3840 + 120:at * 3840 + 1500] for at in range(28)))' > "$work/$1.bar"; }
active() { wait_for "[ \"\$(grep '^menus of' '$work/said-shell' | tail -n 1)\" = 'menus of $1: 0' ]"; }

mkdir -p "$work/applications/Pad.app/Contents"
echo '{"schema": "jinx.bundle/1", "identifier": "org.example.one", "name": "Pad", "version": "1", "entryPoint": "Contents/Info.json"}' > "$work/applications/Pad.app/Contents/Info.json"
"$2" --applications "$work/applications" --pictures "$3" --wallpaper harbor --time 12:00 > "$work/said-shell" 2>&1 &
wait_for "grep -q '^wallpaper harbor' '$work/said-shell'"

# One at a time and in one place, as their shadow is seen through the bar.
look() {
    foot --app-id="org.example.$1" --title=Same --window-size-pixels=300x200 sh -c 'read line' 2> "$work/said-$1" &
    window=$!
    active "org.example.$1"
}
look two
bar two
kill "$window"
active 'the desktop'
look one
wait_for 'bar one; ! cmp -s "$work/one.bar" "$work/two.bar"'
# Once nothing moves in it any more.
wait_for 'cp "$work/one.bar" "$work/before.bar"; bar one; cmp -s "$work/before.bar" "$work/one.bar"'
if [ -n "${PICTURE:-}" ]; then grim "$PICTURE.png"; fi
kill "$window"
active 'the desktop'
look pad
wait_for 'bar pad; cmp -s "$work/one.bar" "$work/pad.bar"'
stop
echo 'names: an application is called what its bundle says'
