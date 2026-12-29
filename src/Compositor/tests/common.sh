# shellcheck shell=bash
# Sourced by the tests, with the compositor as $1: starts it with no
# screen.
# Nothing waits for a time, only for a line or a file.
work=$(mktemp -d)
export XDG_RUNTIME_DIR=$work WLR_BACKENDS=headless LC_ALL=C.UTF-8
log=$work/log

# <file> <x> <y>: the pixel of a 1280x720 PPM, as six hex digits.
pixel() { od -An -tx1 -j $((16 + ($3 * 1280 + $2) * 3)) -N 3 "$work/$1.ppm" | tr -d ' \n'; }
desktop=1e2128
shot() {
    grim -t ppm "$work/$1.ppm" 2>> "$work/said-grim"
    [ "$(head -c 16 "$work/$1.ppm" | tr '\n' ' ')" = 'P6 1280 720 255 ' ] || fail "$1.ppm is not 1280x720"
}

# Whatever a test that failed left running, a stopped client as well.
finish() {
    local left
    left=$(jobs -p)
    # shellcheck disable=SC2086
    if [ -n "$left" ]; then kill -KILL $left 2> /dev/null || true; fi
}
trap finish EXIT

fail() { echo "$(basename "$0"): $*" >&2; tail -n 100 "$log" "$work"/said-* >&2; exit 1; }
wait_for() {
    for _ in $(seq 100); do
        if eval "$1"; then return; fi
        sleep 0.1
    done
    fail "waited 10 s for: $1"
}
# Ends the compositor as systemd would, and expects nothing of any client to be left.
stop() {
    kill "$compositor"
    wait_for '! kill -0 $compositor 2>/dev/null'
    wait "$compositor" || fail "it ended with status $?"
    grep -q '^after the clients: 0 windows, 0 menus, 0 objects$' "$log" || fail 'something was left of the clients'
    grep -q '^stopped' "$log" || fail 'it did not stop as it should'
    rm -rf "$work"
}

# shellcheck disable=SC2154  # a test may set more flags for it
"$1" --testing ${flags[@]+"${flags[@]}"} > "$log" 2>&1 &
compositor=$!
wait_for 'grep -q "^socket" "$log"'
WAYLAND_DISPLAY=$(sed -n 's/^socket //p' "$log")
export WAYLAND_DISPLAY

# <name> <arguments...>: a part of the desktop, once it is shown. Needs the
# compositor's test client as $client.
part() {
    local name=$1
    shift
    # shellcheck disable=SC2154
    PART_NAME=$name "$client" part "$@" > "$work/said-$name" 2>&1 &
    wait_for "grep -q '^size' '$work/said-$name'"
}
# <x> <y> <color>
shows() { shot now; [ "$(pixel now "$1" "$2")" = "$3" ]; }
hides() { ! shows "$@"; }
# <text>: the last line of the compositor's journal.
last() { wait_for "[ \"\$(tail -n 1 '$log')\" = '$1' ]"; }
# <name> <width>x<height>: the size that a red window drew last.
drawn() { wait_for "[ \"\$(grep '^drawn' '$work/said-$1' | tail -n 1)\" = 'drawn $2' ]"; }
# <name> <file>: a red window with that application id, which says what it
# hears there.
red() {
    "$client" named "$1" > "$work/said-$2" 2>&1 &
    wait_for "[ \"\$(grep -c '^window $1 [0-9]*x' '$log')\" = '${3:-1}' ]"
}
