#!/usr/bin/env bash
# The shell's side of the menus, between an application whose menu fills itself
# in and the shell; and that nobody else gets to be the shell.
# usage: desktop.sh <program> <client>
set -euo pipefail
# A container has no systemd: here every process is in the shell's place.
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here")
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/common.sh"
client=$2

"$client" lazy > "$work/said-lazy" 2>&1 & lazy=$!
wait_for 'grep -q "^ready" "$work/said-lazy"'
"$client" desktop > "$work/said-desktop" 2>&1 & shell=$!
wait_for 'grep -q "^left open" "$work/said-desktop"'
wait_for '[ "$(grep -c "^about to show 1" "$work/said-lazy")" = 3 ]'
# Another window becomes active, with the menu still open.
"$client" window > "$work/said-window" 2>&1 &
wait "$shell" || fail 'the shell failed'
wait "$lazy" || fail 'the application failed'
diff - "$work/said-lazy" <<'EOF' || fail 'the application heard something else'
ready
about to show 1
chosen 2
closed
about to show 1
closed
about to show 1
closed
EOF
diff - "$work/said-desktop" <<'EOF' || fail 'the shell heard something else'
menu bar of test.lazy: 1 in 0 kind 2 state 1 key 0+0 _File;
menu bar of test.lazy: 1 in 0 kind 2 state 1 key 0+0 _File; 2 in 1 kind 0 state 1 key 64+110 _New; 3 in 1 kind 0 state 0 key 0+0 Never;
left open
menu bar of :
EOF

# To one that is not the shell none of it is there, and guessing does not help.
for flags in "--shell-cgroup $here/other" "--shell-cgroup /system.slice/jinx-shell@1000.service" ""; do
    name=wayland-$RANDOM
    # shellcheck disable=SC2086
    "$1" --socket "$name" $flags > "$work/log-$name" 2>&1 & other=$!
    wait_for 'grep -q "^socket" "$work/log-$name"'
    WAYLAND_DISPLAY=$name "$client" globals > "$work/said-globals"
    grep -qx jinx_menu_manager_v1 "$work/said-globals" || fail 'the menus are not there'
    if grep -E 'jinx_desktop|layer_shell' "$work/said-globals"; then fail 'any client is told of the shell protocol'; fi
    WAYLAND_DISPLAY=$name "$client" guess > "$work/said-guess" || fail 'the shell protocol was bound by a guess'
    grep -q '^refused: jinx_desktop_v1' "$work/said-guess" || fail 'nothing was guessed'
    kill "$other"
    wait "$other" || fail 'the other compositor failed'
done

stop
echo 'desktop: menus opened, chosen from and closed, and none but the shell is told'
