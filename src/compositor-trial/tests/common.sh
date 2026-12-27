# shellcheck shell=bash
# Sourced by the tests, with the trial as $1: starts it with no screen.
# Nothing waits for a time, only for a line or a file.
work=$(mktemp -d)
export XDG_RUNTIME_DIR=$work WLR_BACKENDS=headless WLR_RENDERER=pixman LC_ALL=C.UTF-8
log=$work/log

fail() { echo "$(basename "$0"): $*" >&2; tail -n 100 "$log" "$work"/said-* >&2; exit 1; }
wait_for() {
    for _ in $(seq 100); do
        if eval "$1"; then return; fi
        sleep 0.1
    done
    fail "waited 10 s for: $1"
}
# Ends the trial by its own key, and expects nothing of any client to be left.
stop() {
    wtype -k F12
    wait_for '! kill -0 $trial 2>/dev/null'
    wait "$trial" || fail "it ended with status $?"
    grep -q '^after the clients: 0 windows, 1 others, 0 menus, 0 objects$' "$log" || fail 'something was left of the clients'
    grep -q '^stopped' "$log" || fail 'it did not stop as it should'
    rm -rf "$work"
}

stdbuf -oL "$1" > "$log" 2>&1 &
trial=$!
wait_for 'grep -q "^socket" "$log"'
WAYLAND_DISPLAY=$(sed -n 's/^socket //p' "$log")
export WAYLAND_DISPLAY
