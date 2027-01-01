#!/usr/bin/env bash
# Files that are pasted into an application that is closed in are there for it, if
# the one they were copied in saw them; and nobody gets a file by this that neither
# had. With the compositor, and where namespaces can be made, as gate.sh.
# usage: paste.sh <jinx-gate> <jinx-confine> <jinx-compositor> <compositor-test-client>
set -euo pipefail
gate=$(realpath "$1") client=$(realpath "$4") compositor=$3
JINX_CONFINE=$(realpath "$2"); export JINX_CONFINE
[ "$(id -u)" != 0 ] || { echo 'paste.sh: not as root' >&2; exit 2; }
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/../../Compositor/tests/common.sh" "$compositor"
point() { "$client" pointer "$@" || fail "pointer $*"; }
says() { wait_for "grep -qxF -- '$2' '$work/said-$1'"; }

export HOME=$work/home DBUS_SESSION_BUS_ADDRESS=unix:path=$work/bus
export DBUS_SYSTEM_BUS_ADDRESS=$DBUS_SESSION_BUS_ADDRESS
docs=$HOME/Documents own=$HOME/Library/Containers/org.example.writer
mkdir -p "$docs" "$own"
dbus-daemon --session --nofork --nopidfile --address="$DBUS_SESSION_BUS_ADDRESS" 2> "$work/said-bus" &
wait_for '[ -S "$work/bus" ]'
echo 'the given' > "$docs/given one.txt"
echo 'the secret' > "$docs/secret.txt"
echo 'of its own' > "$own/made.txt"
ln -s "$docs/secret.txt" "$own/link.txt"

# <application> <arguments of the client...>: closed in, with its own gate.
closed_in() {
    local name=$1
    shift
    # Here, and not only as it starts: else what the last one said is taken for its.
    : > "$work/said-$name"
    "$gate" --app "org.example.$name" --see "$(dirname "$client")" -- "$client" "$@" > "$work/said-$name" 2>&1 & app=$!
}
kept=0
# What was started last copies, by a press on it.
press() {
    local at
    wait_for "[ \"\$(grep -c '^window $1 100x100 at' '$log')\" -gt $kept ]"
    at=$(sed -n "s/^window $1 100x100 at //p" "$log" | tail -n 1)
    point $((at + 50)),$((at + 50)) down up
    says "$1" copied
}
# <path...>: a list of these, copied by a program that sees all the user does.
copied() {
    printf 'file://%s\r\n' "${@// /%20}" > "$work/list"
    : > "$work/said-free"
    "$client" copies free "text/uri-list=$work/list" > "$work/said-free" 2>&1 & free=$!
    kept=0
    wait_for 'grep -q "^shown" "$work/said-free"'
    press free
}
# <path...>: and by one that is closed in, which is ended then: both are of one
# control group here, which has one gate.
copied_inside() {
    local before
    before=$(grep -c '^copied: its application is gone' "$log" || true)
    printf 'file://%s\r\n' "$@" > "$own/list"
    closed_in writer copies writer "text/uri-list=$own/list"
    wait_for 'grep -q "^shown" "$work/said-writer"'
    press writer
    says writer 'gave text/uri-list'
    kill "$app"; wait "$app" 2> /dev/null || true
    wait_for "[ \"\$(grep -c '^copied: its application is gone' '$log')\" -gt $before ]"
}
# Starts the one that pastes, until it has looked at all.
pastes() {
    rm -rf "$HOME/Library/Containers/org.example.reader/in"
    mkdir -p "$HOME/Library/Containers/org.example.reader/in"
    closed_in reader pastes reader "$HOME/Library/Containers/org.example.reader/in"
    says reader 'that is all'
    kill "$app"; wait "$app" 2> /dev/null || true
}
wtype -s 600000 & keyboard=$!

# One that the user's file manager has, and after that is gone, too.
copied "$docs/given one.txt"
pastes
says reader "sees $docs/given one.txt: the given"
grep -q secret "$work/said-reader" && fail 'it heard of another'
kill "$free"
wait_for "grep -q '^copied: its application is gone' '$log'"
pastes
says reader "sees $docs/given one.txt: the given"

# A link put in its place after it was copied leads nowhere.
copied "$docs/given one.txt"
mv "$docs/given one.txt" "$docs/before.txt"
ln -s secret.txt "$docs/given one.txt"
pastes
says reader "does not see $docs/given one.txt"
grep -qF "refused: $docs/given one.txt, which leads elsewhere now" "$work/said-reader" || fail 'the link is not in the log'
kill "$free"

# An application passes on what it has itself, and not what it only names, by its
# own name or by a link in its own folder.
copied_inside "$own/made.txt" "$docs/secret.txt" "$own/link.txt"
pastes
says reader "sees $own/made.txt: of its own"
says reader "does not see $docs/secret.txt"
says reader "does not see $own/link.txt"
# Nor does what it put there count as what the user opened.
! grep -q 'made.txt\|secret' "$HOME/.local/state/jinx/recent-documents" 2> /dev/null || fail 'it is among the recent documents'
kill "$keyboard"
echo 'paste.sh: what was pasted is there, and nothing else'
stop
