#!/usr/bin/env bash
# An application, closed in, with a bus and the settings of a session behind its
# gate: it finds its own, is refused the rest, which is in the log, and gets a file
# once the user chose it. Where namespaces can be made, as escape.sh says.
# usage: gate.sh <jinx-gate> <jinx-confine> <jinx-settings>
set -euo pipefail
gate=$(realpath "$1") confine=$(realpath "$2") settings=$(realpath "$3") here=$(dirname "$(realpath "$0")")
[ "$(id -u)" != 0 ] || { echo 'gate.sh: not as root' >&2; exit 2; }
work=$(mktemp -d)
trap 'kill $(jobs -p) 2> /dev/null || true; wait; rm -rf "$work"' EXIT
fail() { echo "gate.sh: $1" >&2; tail -n +1 "$work"/said-* >&2; exit 1; }
wait_for() {
    for _ in $(seq 200); do
        if eval "$1"; then return; fi
        sleep 0.05
    done
    fail "waited 10 s for: $1"
}

mkdir -p "$work/home/Documents" "$work/run"
chmod 700 "$work/run"
echo 'the chosen' > "$work/home/Documents/chosen file.txt"
echo 'the given' > "$work/home/Documents/given.txt"
export HOME=$work/home XDG_RUNTIME_DIR=$work/run DBUS_SESSION_BUS_ADDRESS=unix:path=$work/run/bus
# One bus is both here.
export DBUS_SYSTEM_BUS_ADDRESS=$DBUS_SESSION_BUS_ADDRESS
dbus-daemon --session --nofork --nopidfile --address="$DBUS_SESSION_BUS_ADDRESS" 2> "$work/said-bus" &
wait_for '[ -S "$work/run/bus" ]'
# The shell, which says whom the user would be asked about.
mkdir -p "$work/home/.cache/jinx/captures"
echo 'of the screen' > "$work/home/.cache/jinx/captures/one.png"
echo 'of another' > "$work/home/.cache/jinx/captures/two.png"
python3 "$here/shell.py" "$work/home/.cache/jinx/captures/one.png" >> "$work/said-capture" 2>&1 &
wait_for 'grep -q ready "$work/said-capture"'
JINX_GATE=$gate JINX_PICK=$work/run/pick "$settings" > "$work/said-settings" 2>&1 &
wait_for 'grep -q "the desktop is" "$work/said-settings"'
# The compositor, and the user, who takes the one file.
python3 - "$work" <<'PYTHON' > "$work/said-user" 2>&1 &
import json, socket, sys
work = sys.argv[1]
window = socket.socket(socket.AF_UNIX); window.bind(work + '/run/wayland-0'); window.listen()
pick = socket.socket(socket.AF_UNIX); pick.bind(work + '/run/pick'); pick.listen()
print('ready', flush=True)
while True:
    asked = pick.accept()[0]
    asked.makefile().readline()
    asked.sendall((json.dumps({'urls': ['file://' + work + '/home/Documents/chosen%20file.txt']}) + '\n').encode())
    asked.close()
PYTHON
wait_for 'grep -q ready "$work/said-user"'

# The sound system, which has a place for those that play and one for those that record.
for whose in plays records; do
    mkdir -p "$work/run/jinx-sound/$whose"
    echo "$whose" > "$work/run/jinx-sound/$whose/whose"
done

app=io.jinx.Trial data=$work/home/Library/Containers/io.jinx.Trial
mkdir -p "$data"
cp "$here/app.py" "$data/"
status=0
JINX_CONFINE=$confine timeout 30 "$gate" --app "$app" -- "$(realpath "$(command -v python3)")" "$data/app.py" "in=$work" "$app" "$work/home/Documents/given.txt" \
    > "$work/said-app" 2>&1 < /dev/null || status=$?
[ "$status" = 3 ] || fail "it ended with $status"
has() { grep -qxF -- "$1" "$work/said-app" || fail "it did not say: $1"; }
# For what is printed; that no file goes with anything else is in GateTests.
has 'negotiated OK AGREE_UNIX_FD'
has 'hello answered'
has 'its-settings answered'
has 'the-desktops answered'
has 'anothers refused'
has 'dark answered'
has 'systemd refused'
has 'names refused'
has 'shared'
has 'hello-system answered'
has 'accounts refused'
has 'systems-systemd refused'
has 'about error'
! grep -q 'sees the log' "$work/said-app" || fail 'it sees the log'
has "sound plays ['whose']"
! grep -q 'where the sound is\|all of the sound' "$work/said-app" || fail 'it has more of the sound than its place'
has 'not there before'
has 'chosen the chosen'
has 'opened with the given'
has 'picture of the screen'
has 'the-shell refused'
! grep -q 'sees another' "$work/said-app" || fail 'it sees a picture that is not its own'
[ "$(grep -v ready "$work/said-capture")" = "asked for $app" ] || fail "the user would be asked for another: $(cat "$work/said-capture")"
has "$app: refused: List of the settings of io.jinx.Files"
has "$app: refused: org.freedesktop.systemd1 org.freedesktop.systemd1.Manager.ListUnits"
[ "$(stat -c %a "$work/home/Library" "$data" | sort -u)" = 700 ] || fail 'others can look into them'
[ -z "$(ls "$work/run/jinx-gates")" ] || fail 'its gate is left behind'

# What it was opened with and what was chosen is known by then, and is there for it
# again when it asks. A link in the place of one, to what it never got, is not
# followed, and what was never opened is not shown.
docs=$work/home/Documents
printf '%s %s\n' "$app" "$docs/chosen file.txt" "$app" "$docs/given.txt" > "$work/wanted"
# Its program is a file that it is given, too.
grep -vF "$data/" "$work/home/.local/state/jinx/recent-documents" | cmp - "$work/wanted" || fail 'what was opened is not known'
echo 'the secret' > "$docs/secret.txt"
rm "$docs/given.txt"
ln -s secret.txt "$docs/given.txt"
echo "another's" > "$docs/other.txt"
echo "io.jinx.Other $docs/other.txt" >> "$work/home/.local/state/jinx/recent-documents"
cp "$here/recent.py" "$here/documents.py" "$data/"
status=0
JINX_CONFINE=$confine timeout 30 "$gate" --app "$app" -- "$(realpath "$(command -v python3)")" "$data/recent.py" "in=$docs" > "$work/said-recent" 2>&1 < /dev/null || status=$?
[ "$status" = 3 ] || fail "with its recent documents it ended with $status"
[ "$(grep -v '^io.jinx' "$work/said-recent")" = "$(printf '%s\n' 'before no' 'the chosen again yes' 'a link no' 'never opened no' "another's no" 'cleared')" ] || fail 'its recent documents are others'
grep -qF "$app: refused: $docs/given.txt, which leads elsewhere now" "$work/said-recent" || fail 'the link is not in the log'
[ "$(cat "$work/home/.local/state/jinx/recent-documents")" = "io.jinx.Other $docs/other.txt" ] || fail 'they are not forgotten'

# What the user chose and it keeps is there at the next start without a question, a
# folder with what is in it, and nothing that was never chosen. A link in the place of
# one is not followed. Who changes the system's settings takes it back, and no other.
mkdir "$docs/folder"
echo 'in the folder' > "$docs/folder/in it.txt"
echo 'the kept' > "$docs/kept.txt"
echo 'the swapped' > "$docs/swapped.txt"
kept() {
    local who=$1 rights=$2 status=0 its
    shift 2
    its=$work/home/Library/Containers/$who
    mkdir -p "$its"
    cp "$here/kept.py" "$here/documents.py" "$its/"
    JINX_CONFINE=$confine timeout 30 "$gate" --app "$who" ${rights:+"$rights"} -- "$(realpath "$(command -v python3)")" "$its/kept.py" "in=$docs" "$@" > "$work/said-kept" 2>&1 < /dev/null || status=$?
    [ "$status" = 3 ] || fail "keeping its files it ended with $status"
    grep -v "^$who: \|^refused: " "$work/said-kept"
}
same() { [ "$1" = "$2" ] || fail "$3: $1"; }
same "$(kept "$app" '' keep "$docs/folder" "$docs/kept.txt" "$docs/swapped.txt")" \
    "$(printf '%s\n' 'before none' 'a folder True again True a file True and another True' 'in the folder False never chosen False all False' 'a way around False')" 'it keeps others'
rm "$docs/swapped.txt"
ln -s secret.txt "$docs/swapped.txt"
same "$(kept "$app" '' again "$app")" "$(printf '%s\n' 'in the folder the kept nothing nothing' 'asked for False nothing' "others' refused refused" 'kept some')" 'the next start sees others'
same "$(kept io.jinx.Other '' again "$app")" "$(printf '%s\n' 'nothing nothing nothing nothing' 'asked for False nothing' "others' refused refused" 'kept none')" 'another sees what it keeps'
same "$(kept io.jinx.Other --settings settings "$app")" 'granted some' 'the settings do not see what is kept'
same "$(kept "$app" '' after)" "$(printf '%s\n' 'nothing the kept' 'kept none')" 'what was taken back is there'
[ ! -e "$work/home/.local/state/jinx/kept-files/$app" ] || fail 'a list of nothing is left'

# Another start finds what the first one left for it. What may read the log and
# change the system's settings can do that, and no more of the rest.
cp "$here/more.py" "$data/"
status=0
JINX_CONFINE=$confine timeout 30 "$gate" --app "$app" --logs --settings --microphone -- "$(realpath "$(command -v python3)")" "$data/more.py" "in=$work" \
    > "$work/said-more" 2>&1 < /dev/null || status=$?
[ "$status" = 3 ] || fail "with more it ended with $status"
[ "$(grep -v '^refused: ' "$work/said-more")" = "$(printf '%s\n' 'shared was-here' 'sound records' 'the log yes' 'to write it no' "the user's files no" 'network no')" ] || fail 'with more rights it has others'

# What the machine does it asks for, and gets that and no more; what is the user's
# to end it ends by the number and the start, and nothing else of that number.
cp "$here/machine.py" "$data/"
sleep 300 &
victim=$!
for right in --readings --processes; do
    status=0
    JINX_CONFINE=$confine timeout 30 "$gate" --app "$app" "$right" -- "$(realpath "$(command -v python3)")" "$data/machine.py" "$victim" \
        > "$work/said-$right" 2>&1 < /dev/null || status=$?
    [ "$status" = 3 ] || fail "with $right it ended with $status"
done
[ "$(grep -v '^io.jinx' "$work/said---readings")" = "$(printf '%s\n' 'sees it itself no' 'stat yes' 'command no' 'environment no' 'folder no' 'files no' 'nonsense no' 'end of another no' 'end no')" ] || fail 'with --readings it has others'
[ "$(grep -v '^io.jinx' "$work/said---processes")" = "$(printf '%s\n' 'sees it itself no' 'stat yes' 'command yes' 'environment no' 'folder no' 'files yes' 'nonsense no' 'end of another yes' 'still there yes' 'end yes')" ] || fail 'with --processes it has others'
wait "$victim" && fail 'what it ended runs' || true
grep -qF "$app: refused: asking the machine for" "$work/said---processes" || fail 'the log does not have what it was refused'

# Who looks around in the local network is asked about first, by the name that the gate
# knows, and only who may ask for that at all. What speaks past the gate is not there.
mkdir -p "$work/home/Library/Containers/io.jinx.Other"
nearby() {
    local who=$1 status=0
    shift
    cp "$here/nearby.py" "$work/home/Library/Containers/$who/"
    JINX_CONFINE=$confine timeout 30 "$gate" --app "$who" "$@" -- "$(realpath "$(command -v python3)")" "$work/home/Library/Containers/$who/nearby.py" \
        > "$work/said-nearby" 2>&1 < /dev/null || status=$?
    [ "$status" = 3 ] || fail "looking around it ended with $status"
    grep -v "^$who: \|^refused: " "$work/said-nearby"
}
: > "$work/said-capture"
[ "$(nearby io.jinx.Trial --nearby)" = "$(printf '%s\n' 'how it is called refused' 'who is there answered' 'its own name refused' "avahi refused" 'says so itself refused')" ] || fail 'the one who may look around has others'
grep -qx "asked whether io.jinx.Trial network.local may" "$work/said-capture" || fail 'nobody is asked'
[ "$(nearby io.jinx.Other --nearby)" = "$(printf '%s\n' 'how it is called refused' 'who is there refused' 'its own name refused' "avahi refused" 'says so itself refused')" ] || fail 'a no is none'
: > "$work/said-capture"
[ "$(nearby io.jinx.Trial)" = "$(printf '%s\n' 'how it is called refused' 'who is there refused' 'its own name refused' "avahi refused" 'says so itself refused')" ] || fail 'who may not ask looks around'
[ ! -s "$work/said-capture" ] || fail "the user is asked for nothing: $(cat "$work/said-capture")"
echo 'gate.sh: passed'
