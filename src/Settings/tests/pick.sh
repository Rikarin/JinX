#!/usr/bin/env bash
# An application asks the portal for a file: the question reaches the window's
# program, the answer only who asked, and what nobody waits for is taken back.
# The window is played by a few lines here (src/Picker has its own tests).
# usage: pick.sh <jinx-settings>
set -euo pipefail
program=$(realpath "$1") here=$(dirname "$(realpath "$0")")
work=$(mktemp -d)
trap 'kill $(jobs -p) 2> /dev/null || true; wait; rm -rf "$work"' EXIT
fail() { echo "pick.sh: $1" >&2; tail -n +1 "$work"/said-* >&2; exit 1; }
wait_for() {
    for _ in $(seq 200); do
        if eval "$1"; then return; fi
        sleep 0.05
    done
    fail "waited 10 s for: $1"
}

export XDG_RUNTIME_DIR=$work DBUS_SESSION_BUS_ADDRESS=unix:path=$work/bus JINX_PICK=$work/pick
dbus-daemon --session --nofork --nopidfile --address="$DBUS_SESSION_BUS_ADDRESS" 2> "$work/said-bus" &
wait_for '[ -S "$work/bus" ]'
"$program" > "$work/said-portal" 2>&1 &
wait_for 'grep -q "the desktop is" "$work/said-portal"'
ask() { "$here/ask.py" "$@"; }

# Nobody shows a window.
[[ "$(ask OpenFile Open)" == *'answered 2' ]] || fail 'with no window it did not end'

# A window that answers with the file `answer`, once there is one, and says when
# it was taken back.
cat > "$work/window.py" <<'WINDOW'
import os, select, socket, sys, threading, time
work = sys.argv[1]
server = socket.socket(socket.AF_UNIX); server.bind(work + '/pick'); server.listen()
def one(asked, n):
    with open(f'{work}/asked-{n}.new', 'wb') as f: f.write(asked.makefile('rb').readline())
    os.rename(f'{work}/asked-{n}.new', f'{work}/asked-{n}')
    while True:
        if select.select([asked], [], [], 0.05)[0]:
            open(f'{work}/withdrawn-{n}', 'w').close(); return
        if os.path.exists(f'{work}/answer-{n}'):
            asked.sendall(open(f'{work}/answer-{n}', 'rb').read()); asked.close(); return
n = 0
while True:
    asked = server.accept()[0]; n += 1
    threading.Thread(target=one, args=(asked, n), daemon=True).start()
WINDOW
python3 "$work/window.py" "$work" 2> "$work/said-window" &
wait_for '[ -S "$work/pick" ]'
said() { python3 -c 'import json, sys; q = json.load(open(sys.argv[1])); print(*[q[k] if k != "filters" else [(f["name"], f["patterns"]) for f in q[k]] for k in sys.argv[2:]], sep="|")' "$work/asked-$1" "${@:2}"; }

# Two at a time, answered the other way round.
ask OpenFile 'Open "it"' accept_label=_Take multiple=1 current_folder=/tmp/ä handle_token=mine \
    'filters=Pictures:*.png,image/png;Text:text/plain' > "$work/said-first" & first=$!
wait_for '[ -f "$work/asked-1" ]'
ask SaveFile Save current_name=new.txt handle_token=../bad > "$work/said-second" & second=$!
wait_for '[ -f "$work/asked-2" ]'
[[ "$(said 1 kind title accept folder filters)" == "files|Open \"it\"|Take|/tmp/ä|[('Pictures', ['*.png']), ('Text', [])]" ]] || fail "asked: $(said 1 kind title accept folder filters)"
[[ "$(said 2 kind name)" == 'save|new.txt' ]] || fail "asked: $(said 2 kind name)"
[[ "$(cat "$work/said-first")" =~ ^'asked /org/freedesktop/portal/desktop/request/'1_[0-9]+/mine$ ]] || fail 'its object is not where it was told'
[[ "$(cat "$work/said-second")" =~ /jinx[0-9]+$ ]] || fail 'a word that is none was taken'
# The colors are still answered for while a user thinks, and nobody closes
# another's question.
"$program" write io.jinx.Desktop appearance light || fail 'it does not answer while a window is open'
[ "$(ask x x --close-of "$(cut -d' ' -f2 "$work/said-first")")" = refused ] || fail "one closed another's"
echo '{"urls": ["file:///tmp/new.txt"]}' > "$work/answer-2"
wait "$second"
grep -qx 'answered 0 file:///tmp/new.txt' "$work/said-second" || fail 'the new file'
echo '{"urls": ["file:///a%20b", "file:///c"]}' > "$work/answer-1"
wait "$first"
grep -qx 'answered 0 file:///a%20b file:///c' "$work/said-first" || fail 'the files'

# Closed by the user, taken back by who asked, and left by them.
echo '{"urls": []}' > "$work/answer-3"
[[ "$(ask OpenFile Open directory=1)" == *'answered 1' ]] || fail 'closed by the user'
[ "$(said 3 kind)" = folder ] || fail 'a folder was asked for'
[[ "$(ask OpenFile Open --close)" == *closed ]] || fail 'it was not taken back'
wait_for '[ -f "$work/withdrawn-4" ]'
# Itself, and not a shell around it, which is what is killed.
"$here/ask.py" OpenFile Open > "$work/said-gone" & gone=$!
wait_for '[ -f "$work/asked-5" ]'
kill "$gone"
wait_for '[ -f "$work/withdrawn-5" ]'
echo gibberish > "$work/answer-6"
[[ "$(ask OpenFile Open)" == *'answered 2' ]] || fail 'gibberish is an answer'
version=$(dbus-send --session --print-reply=literal --dest=org.freedesktop.portal.Desktop /org/freedesktop/portal/desktop \
    org.freedesktop.DBus.Properties.Get string:org.freedesktop.portal.FileChooser string:version)
[[ "$version" == *'uint32 4'* ]] || fail "version: $version"
echo 'pick: asked, answered to who asked, and taken back'
