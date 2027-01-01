#!/usr/bin/env bash
# What is chosen in the menu of a right click closes the menu's window, and not
# the terminal: only a desktop has windows that close while a frame is made.
# usage: menu.sh <compositor> <terminal> <compositor's test client>
set -euo pipefail
terminal=$2 client=$3
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/../../Compositor/tests/common.sh"
export HOME=$work SHELL=/bin/sh
lives() { kill -0 "$running" 2> /dev/null || fail 'the terminal is gone'; }
differs() { lives; shot now; [ "$(pixel now "$1" "$2")" != "$(pixel bare "$1" "$2")" ]; }

"$terminal" > "$work/said-terminal" 2>&1 & running=$!
wait_for 'grep -q "^window io.jinx.Terminal" "$log"'
# Below its first line, where nothing is but its ground.
wait_for 'shot bare; [ "$(pixel bare 330 304)" != "$desktop" ]'
for _ in 1 2 3; do
    "$client" pointer 300,300 down2 up2
    wait_for 'differs 330 304'
    # Copy.
    "$client" pointer 340,320 down up
    wait_for '! differs 330 304'
done

lives
kill "$running"
wait "$running" || true
stop
