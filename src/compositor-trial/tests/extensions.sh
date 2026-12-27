#!/usr/bin/env bash
# JinX's own protocols, as the trial serves them: to a client that makes every
# mistake there is, to one with two menus, and to jinx-wl-demo, whose tables are
# wayland-scanner's and not ours.
# usage: extensions.sh <program> <client> <jinx-wl-demo>
set -euo pipefail
# shellcheck source=src/compositor-trial/tests/common.sh
. "$(dirname "$0")/common.sh"
client=$2 demo=$3

said() { grep -qxF -- "$1" "$2" || fail "'$1' was not said"; }

timeout 60 "$client" > "$work/said-mistakes" || fail 'the mistakes went wrong'
[ "$(grep -c '^refused: ' "$work/said-mistakes")" = 12 ] || fail 'not every mistake was refused'
[ "$(grep -c '^allowed: ' "$work/said-mistakes")" = 7 ] || fail 'not every oddity was allowed'
said 'menu of 7: 3 1 5 4 6 7 2' "$log"
said 'menu of 5: 3 1 5 4 2' "$log"
said 'menu of 50000' "$log"
said 'menu of 0: ' "$log"

stdbuf -oL "$client" menus > "$work/said-menus" &
menus=$!
wait_for 'grep -q "^ready" "$work/said-menus"'
wtype -M logo j -m logo
wait_for 'grep -q "^window gone" "$work/said-menus"'
wtype -M logo j -m logo
wait_for '! kill -0 $menus 2>/dev/null'
wait "$menus" || fail 'the client with two menus failed'
[ "$(grep '^chosen' "$work/said-menus")" = "chosen 20 of the window's
chosen 10 of the client's" ] || fail 'the wrong menu was asked'

stdbuf -oL "$demo" --frames 100000 > "$work/said-demo" 2>&1 &
shown=$!
wait_for 'grep -q "^decoration shadow 2 radius 10 inset 4 controls 3 drag 1" "$log"'
wait_for 'grep -q "^window io.jinx.WaylandDemo 640x480" "$log"'
wtype -M logo n -m logo
wait_for 'grep -q "menu item 2 activated" "$work/said-demo"'
said 'JINX-WL-DEMO: shadow margins 24,12,24,24' "$work/said-demo"
said 'menu of 6: 1 2 3 4 5 6' "$log"
# It ends with no goodbye, and everything of its goes.
kill -9 "$shown"
wait "$shown" 2> /dev/null || true

stop
echo 'extensions: mistakes refused, menus asked, decorations told'
