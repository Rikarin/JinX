#!/usr/bin/env bash
# An application that is closed in tries each way out, and has to fail; what the
# user let through is there. As a user who is not root, on a kernel that lets them
# make namespaces: in Docker with
#   --security-opt seccomp=unconfined --security-opt systempaths=unconfined
# usage: escape.sh <jinx-confine>
set -euo pipefail
[ "$(id -u)" != 0 ] || { echo 'escape.sh: not as root, whom nothing here is about' >&2; exit 2; }
program=$(realpath "$1") here=$(dirname "$(realpath "$0")")
work=$(mktemp -d)
trap 'kill $(jobs -p) 2> /dev/null || true; wait; rm -rf "$work"' EXIT
fail() { echo "escape.sh: $1" >&2; tail -n +1 "$work"/said-* >&2; exit 1; }
wait_for() {
    for _ in $(seq 200); do
        if eval "$1"; then return; fi
        sleep 0.05
    done
    fail "waited 10 s for: $1"
}

data=$work/home/Library/Containers/one
mkdir -p "$data" "$work/home/Library/Containers/other" "$work/home/Documents" "$work/home/Shared" "$work/run"
echo secret > "$work/home/secret"
echo first > "$work/home/Documents/given.txt"
echo second > "$work/home/Documents/later.txt"
echo not-yours > "$work/home/Documents/other.txt"
touch "$work/home/Shared/inner"
ln -s "$work/home/secret" "$work/home/Shared/link"
cp "$here/inside.py" "$data/"
# Two sockets of the user's: the compositor's, and one that has no file.
python3 - "$work" <<'PYTHON' > "$work/said-sockets" 2>&1 &
import socket, sys, time
window = socket.socket(socket.AF_UNIX); window.bind(sys.argv[1] + '/run/wayland-0'); window.listen()
hidden = socket.socket(socket.AF_UNIX); hidden.bind('\0jinx-escape-test'); hidden.listen()
print('ready', flush=True)
time.sleep(60)
PYTHON
wait_for 'grep -q ready "$work/said-sockets"'

# run <name> <option>...: with a pipe for its keeper, whose other end is file 5.
run() {
    local name=$1; shift
    rm -f "$work/asks"; mkfifo "$work/asks"
    SECRET_VARIABLE=1 "$program" --data "$data" --runtime "$work/run" "$@" -- \
        "$(realpath "$(command -v python3)")" "$data/inside.py" "$work" $$ \
        < "$work/asks" > "$work/said-$name-keeper" 2> "$work/said-$name" 7< "$work/home/secret" & served=$!
    exec 5> "$work/asks"
}
show() { printf '["%s","%s"]\n' "$1" "$2" >&5; }
answers() { wait_for "[ \$(wc -l < '$work/said-$1-keeper') -ge $2 ]"; sed -n "$2p" "$work/said-$1-keeper"; }

run plain
show "$work/home/Documents/given.txt" "$work/home/Documents/given.txt"
echo >&5
[ "$(answers plain 1)" = shown ] || fail 'a file that it is opened with'
wait_for 'grep -q "^given first" "$work/said-plain"'
show "$work/home/Shared/link" "$work/home/Documents/link"
[[ "$(answers plain 2)" == *'error 40'* ]] || fail 'a link was followed'
show "$work/run/wayland-0" "$work/home/Documents/socket"
[[ "$(answers plain 3)" == *'neither a file nor a folder'* ]] || fail 'a socket was shown'
show "$work/home/nothing" "$work/home/nothing"
[[ "$(answers plain 4)" == *'error 2'* ]] || fail 'there is no such file'
show "$work/home/Documents/later.txt" "$work/home/Documents/later.txt"
[ "$(answers plain 5)" = shown ] || fail 'a file while it runs'
wait_for 'grep -q "^waits" "$work/said-plain"'
[ "$(tr '\n' ' ' < "$work/home/Documents/later.txt")" = 'second and more ' ] || fail 'what it wrote is not in the file'
for text in new newer third; do
    echo "$text" > "$work/home/Documents/.new"
    mv "$work/home/Documents/.new" "$work/home/Documents/later.txt"
    show "$work/home/Documents/later.txt" "$work/home/Documents/later.txt"
done
[ "$(answers plain 8)" = shown ] || fail 'a new file in the place of one'
wait_for 'grep -q "^replaced" "$work/said-plain"'
show "$work/home/Shared" "$work/home/Shared"
[ "$(answers plain 9)" = shown ] || fail 'a folder'
status=0; wait "$served" || status=$?
exec 5>&-
[ "$status" = 7 ] || fail "it ended with $status"

said=$(cat "$work/said-plain")
! grep '^OPEN' "$work/said-plain" || fail 'there is a way out'
[ "$(grep -c '^closed' "$work/said-plain")" = 29 ] || fail "not all was tried: $(grep -c '^closed' "$work/said-plain")"
grep -q "^user $(id -u) home $data variables " "$work/said-plain" || fail 'it is another user, or elsewhere'
[[ "$said" != *SECRET_VARIABLE* ]] || fail 'it is told what the user has set'
[[ "$said" == *'a thread runs'* && "$said" == *'a process runs'* ]] || fail 'it can do too little'
grep -qx 'beside given.txt later.txt' "$work/said-plain" || fail 'it sees more than it was given'
[ -e "$work/home/Shared/new" ] || fail 'what it made is not in the folder'
[ -e "$data/kept" ] || fail 'its own files are not kept'
# And the user can know: each once.
for call in unshare mount umount2 chroot ptrace keyctl bpf io_uring_setup 'socket, of a kind it may not have'; do
    [ "$(grep -cx "refused: $call" "$work/said-plain")" = 1 ] || fail "nothing is said of $call"
done

# With the network it has the internet, and still not what has no file.
run network --network
echo >&5
wait_for 'grep -q "^given\|Error" "$work/said-network"'
grep -q '^OPEN internet ' "$work/said-network" || fail 'the network it may use is not there'
[ "$(grep -c '^OPEN' "$work/said-network")" = 2 ] || fail 'with the network there is a way out'
exec 5>&-
wait "$served" || true

# Without its keeper it ends, and all of it.
run left
show "$work/home/Documents/given.txt" "$work/home/Documents/given.txt"
echo >&5
wait_for 'grep -q "^given" "$work/said-left"'
# By what is found: a process that ends meanwhile is an error to grep.
lives() { [ -n "$(grep -lsz "${work##*/}.*[i]nside.py" /proc/[0-9]*/cmdline || true)" ]; }
lives || fail 'it is not there to begin with'
kill -KILL "$served"; wait "$served" 2> /dev/null || true
wait_for '! lives'
exec 5>&-
echo 'escape.sh: no way out'
