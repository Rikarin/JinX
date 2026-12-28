#!/usr/bin/env bash
# A status item, between an application that has no window and the shell.
# usage: status.sh <program> <client>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here")
# shellcheck source=src/compositor/tests/common.sh
. "$(dirname "$0")/common.sh"
client=$2

"$client" status > "$work/said-status" 2>&1 & item=$!
wait_for 'grep -q "^ready" "$work/said-status"'
"$client" status-shell > "$work/said-shell" 2>&1 & shell=$!
wait "$shell" || fail 'the shell failed'
wait "$item" || fail 'the application failed'
diff - "$work/said-status" <<'EOF' || fail 'the application heard something else'
ready
about to show 0
about to show 2
closed
about to show 0
chosen 1
closed
chosen 4
EOF
diff - "$work/said-shell" <<'EOF' || fail 'the shell heard something else'
M4 4H20V20H4Z '42%' Battery: 1 in 0 state 3 Percentage; 2 in 0 state 1 More; 3 in 2 state 1 Deep; 4 in 0 state 1 Remove;
M4 4H20V20H4Z '42%' Battery: 1 in 0 state 1 Percentage; 2 in 0 state 1 More; 3 in 2 state 1 Deep; 4 in 0 state 1 Remove;
M4 4H20V20H4Z '' Battery: 1 in 0 state 1 Percentage; 2 in 0 state 1 More; 3 in 2 state 1 Deep; 4 in 0 state 1 Remove;
removed
EOF
"$client" status-many > "$work/said-many" 2>&1 || fail 'a ninth was let through'

# One whose application is killed goes too.
"$client" status > "$work/said-status" 2>&1 & item=$!
wait_for 'grep -q "^ready" "$work/said-status"'
kill -KILL "$item"
stop
echo 'status: an item shown, opened, chosen from and gone'
