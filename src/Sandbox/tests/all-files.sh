#!/usr/bin/env bash
# What sees all files of the machine, as Files does, closed in otherwise. Not as
# root, where namespaces can be made, as escape.sh says.
# usage: all-files.sh <jinx-confine> [<program to run there as well>...]
set -euo pipefail
program=$(realpath "$1") here=$(dirname "$(realpath "$0")"); shift
[ "$(id -u)" != 0 ] || { echo 'all-files.sh: not as root' >&2; exit 2; }
# Not in /run, which is another inside, and the sockets are where a session has them.
work=$(mktemp -d)
trap 'kill $(jobs -p) 2> /dev/null || true; wait; rm -rf "$work"' EXIT
fail() { echo "all-files.sh: $1" >&2; tail -n +1 "$work"/said-* >&2; exit 1; }
mkdir -p "$work/home/Documents" "$work/home/Trash" "$work/run"
echo secret > "$work/home/secret"
python3 - "$work" <<'PYTHON' > "$work/said-sockets" 2>&1 &
import socket, sys, time
held = []
for name in (sys.argv[1] + '/run/wayland-0', sys.argv[1] + '/run/other', '\0jinx-escape-test'):
    one = socket.socket(socket.AF_UNIX); one.bind(name); one.listen(); held.append(one)
print('ready', flush=True)
time.sleep(60)
PYTHON
for _ in $(seq 200); do ! grep -q ready "$work/said-sockets" || break; sleep 0.05; done
grep -q ready "$work/said-sockets" || fail 'no sockets'

# run <name> <program> <argument>...: whose keeper goes on while file 5 is open.
run() {
    local name=$1; shift
    rm -f "$work/asks"; mkfifo "$work/asks"
    "$program" --data "$work/home" --runtime "$work/run" --all-files -- "$@" < "$work/asks" > "$work/said-keeper" 2> "$work/said-$name" & served=$!
    exec 5> "$work/asks"
    echo >&5
    status=0; wait "$served" || status=$?
    exec 5>&-
}
run app "$(realpath "$(command -v python3)")" "$here/all-files.py" "$work" $$
[ "$status" = 7 ] || fail "it ended with $status"
! grep '^OPEN\|^CANNOT' "$work/said-app" || fail 'there is a way out, or too little that it can do'
[ "$(grep -c '^can ' "$work/said-app")" = 6 ] && [ "$(grep -c '^closed ' "$work/said-app")" = 11 ] || fail 'not all was tried'
grep -qx "home $work/home $work/home" "$work/said-app" || fail 'it is not at home'
[ "$(stat -c %i "$work/home/Trash/made")" = "$(stat -c %i "$work/home/Documents/linked")" ] || fail 'what it moved is not here'

for tests in "$@"; do
    run tests "$(realpath "$tests")"
    [ "$status" = 0 ] || fail "$tests"
    grep 'test result' "$work/said-tests"
done
echo 'all-files.sh: passed'
