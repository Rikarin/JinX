#!/usr/bin/env bash
# A press on the wallpaper makes the desktop active, with the menus of Files in
# the bar; one of the second button opens its menu there, from which another
# wallpaper is chosen, and that is kept. (The places are those of the font.)
# usage: desktop.sh <compositor> <shell> <folder of pictures> <compositor's test client> <jinx-settings>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here")
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/../../Compositor/tests/common.sh"
# shellcheck source=src/Shell/tests/bus.sh
. "$(dirname "$0")/bus.sh"
client=$4
says() { wait_for "grep -q '$2' '$work/said-$1'"; }
last() { wait_for "[ \"\$(grep '^menus of' '$work/said-shell' | tail -n 1)\" = '$1' ]"; }
differs() { shot now; [ "$(pixel now "$1" "$2")" != "$(pixel bare "$1" "$2")" ]; }
same() { shot now; [ "$(pixel now "$1" "$2")" = "$(pixel bare "$1" "$2")" ]; }
mkdir "$work/state"
start_settings "$5"
export STATE_DIRECTORY=$work/state

# Its keys are the wallpaper's to hear.
wtype -s 60000 &
"$2" --pictures "$3" --time 12:00 > "$work/said-shell" 2>&1 & shell=$!
says shell '^wallpaper'
last 'menus of the desktop: 0'
foot --app-id=one --window-size-pixels=300x200 sh -c 'read line' 2> "$work/said-one" &
last 'menus of one: 0'
"$client" pointer 1000,500 down up
last 'menus of the desktop: 0'

# The second button's menu is where the press was, and goes with Escape or a
# press beside it.
wait_for 'shot bare; [ "$(pixel bare 640 4)" != "$desktop" ]'
for way in escape beside; do
    "$client" pointer 700,300 down2 up2
    wait_for 'differs 720 330'
    # Beyond its shadow.
    same 640 300 || fail 'the menu is not where the press was'
    if [ $way = escape ]; then wtype -k Escape; else "$client" pointer 1000,600 down up; fi
    wait_for 'same 720 330'
done

# From the last item to what opens beside it, and to the last wallpaper there.
"$client" pointer 700,300 down2 up2
wait_for 'differs 720 330'
"$client" pointer 760,398
wait_for 'differs 900 398'
names=$(cd "$3" && printf '%s\n' *.svg | LC_ALL=C sort)
name=$(tail -n 1 <<< "$names")
"$client" pointer "900,$((412 + 24 * $(wc -l <<< "$names")))" down up
kept wallpaper "${name%.svg}"
wait_for "grep '^wallpaper' '$work/said-shell' | tail -n 1 | grep -q '^wallpaper ${name%.svg} of 12:00'"
# Chosen elsewhere, it is that one at once.
first=$(head -n 1 <<< "$names")
"$settings" write io.jinx.Shell wallpaper "${first%.svg}"
wait_for "grep '^wallpaper' '$work/said-shell' | tail -n 1 | grep -q '^wallpaper ${first%.svg} of 12:00'"
"$settings" write io.jinx.Shell wallpaper "${name%.svg}"
wait_for "grep '^wallpaper' '$work/said-shell' | tail -n 1 | grep -q '^wallpaper ${name%.svg} of 12:00'"
kill -KILL "$shell"
# This time with Files, which its shortcuts open.
contents=$work/applications/Files.app/Contents
mkdir -p "$contents"
echo '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 8 8"/>' > "$contents/icon.svg"
printf '{"schema": "jinx.bundle/1", "identifier": "io.jinx.Files", "name": "Files", "version": "1", "entryPoint": "Contents/icon.svg", "icon": "Contents/icon.svg"}' > "$contents/Info.json"
python3 - "$work/open" > "$work/said-opener" <<'PY' &
import socket, sys
server = socket.socket(socket.AF_UNIX)
server.bind(sys.argv[1])
server.listen()
print("listening", flush=True)
while True:
    print(server.accept()[0].makefile().readline().strip(), flush=True)
PY
says opener '^listening'
export HOME=$work/home
mkdir -p "$HOME/Desktop"
echo text > "$HOME/Desktop/a.txt"
export XDG_DATA_HOME=$HOME/.local/share
"$2" --pictures "$3" --time 12:00 --applications "$work/applications" --socket "$work/open" > "$work/said-again" 2>&1 &
says again "^wallpaper ${name%.svg} of 12:00"
"$client" pointer 1000,500 down up
wait_for "grep '^menus of' '$work/said-again' | tail -n 1 | grep -q '^menus of the desktop: 0'"
# The shell goes by the keys' numbers, which wtype gives in the order they come,
# from Escape's on: the 48 before N are let go without having been pressed.
before=()
for number in $(seq 48); do before+=(-p "$(printf 'U%04X' $((0x400 + number)))"); done
wtype "${before[@]}" -M logo -k n -m logo
says opener "Files.app.*$HOME"

# The file is over the wallpaper, in the corner at the top right; one that comes
# from elsewhere is below it, and goes as it does there. (In places of 112, 8 from
# the edges, below the bar.)
wait_for 'differs 1216 74'
same 1216 186 || fail 'there is something where no icon is'
echo text > "$HOME/Desktop/b.txt"
wait_for 'differs 1216 186'
rm "$HOME/Desktop/b.txt"
wait_for 'same 1216 186'

# New Folder in the menu makes one, and what is typed then is its name. Return
# is the key 28: the others are let go first, as in approval.sh.
"$client" pointer 700,300 down2 up2
wait_for 'differs 720 330'
"$client" pointer 760,318 down up
wait_for '[ -d "$HOME/Desktop/Unnamed" ]'
wait_for 'differs 1216 186'
before=()
for number in $(seq 27); do before+=(-p "F$number"); done
wtype -p x New
wtype "${before[@]}" -k Return
wait_for '[ -d "$HOME/Desktop/New" ] && [ ! -e "$HOME/Desktop/Unnamed" ]'

# The menu of the file: an alias of it, and an archive, which are below the folder.
"$client" pointer 1216,74 down2 up2
wait_for 'differs 1160 302'
"$client" pointer 1160,278 down up
wait_for '[ "$(readlink "$HOME/Desktop/a alias.txt")" = "$HOME/Desktop/a.txt" ]'
# While that menu closes, a click is no more than what closes it.
wait_for 'same 1160 302'
"$client" pointer 1216,74 down2 up2
wait_for 'differs 1160 302'
"$client" pointer 1160,230 down up
wait_for '[ -s "$HOME/Desktop/a.txt.zip" ]'
python3 -c 'import sys, zipfile; assert zipfile.ZipFile(sys.argv[1]).read("a.txt") == b"text\n"' "$HOME/Desktop/a.txt.zip" || fail 'the archive does not have the file'
rm "$HOME/Desktop/a alias.txt" "$HOME/Desktop/a.txt.zip"
wait_for 'same 1216 298 && same 1216 410'

# What takes long has a window with a button that stops it, and nothing is left of
# a copy that was stopped. (So large a file is copied for minutes, and has nothing
# in it that takes room.)
truncate -s 500G "$HOME/Desktop/a.txt"
"$client" pointer 1216,74 down2 up2
wait_for 'differs 1160 302'
"$client" pointer 1160,230 down up
wait_for "grep -q '^window io.jinx.Shell 440x' '$log'"
at=$(sed -n 's/^window io.jinx.Shell 440x.* at //p' "$log")
if [ -n "${PICTURE:-}" ]; then sleep 5; grim "$PICTURE-work.png"; fi
"$client" pointer "$((at + 412)),$((at + 28 + 68))" down up
wait_for "grep -q '^window closed, 1 left' '$log'"
wait_for '[ -z "$(find "$HOME/Desktop" -name "*copy*" -o -name ".jinx-part*")" ]'
echo text > "$HOME/Desktop/a.txt"

# Dragged onto it the file is in it, and the folder goes to the Trash with it.
"$client" pointer 1216,74 down 1200,90 1216,186 up
wait_for '[ -f "$HOME/Desktop/New/a.txt" ] && [ ! -e "$HOME/Desktop/a.txt" ]'
wait_for 'same 1216 74'
"$client" pointer 1216,186 down up
before=()
for number in $(seq 13); do before+=(-p "$(printf 'U%04X' $((0x500 + number)))"); done
wtype "${before[@]}" -M logo -k BackSpace -m logo
wait_for '[ -f "$XDG_DATA_HOME/Trash/files/New/a.txt" ] && [ ! -e "$HOME/Desktop/New" ]'
wait_for 'same 1216 186'

# Command-Z takes back one after the other, Command-Shift-Z does it again.
command() {
    local number before=()
    for number in $(seq 43); do before+=(-p "$(printf 'U%04X' $((0x500 + number)))"); done
    if [ "$1" = undo ]; then wtype "${before[@]}" -M logo -k z -m logo; else wtype "${before[@]}" -M logo -M shift -k z -m shift -m logo; fi
}
command undo
wait_for '[ -f "$HOME/Desktop/New/a.txt" ] && [ ! -e "$XDG_DATA_HOME/Trash/files/New" ]'
# Where it was.
wait_for 'differs 1216 186'
same 1216 74 || fail 'it came back to another place'
command undo
wait_for '[ -f "$HOME/Desktop/a.txt" ] && [ ! -e "$HOME/Desktop/New/a.txt" ]'
command redo
wait_for '[ -f "$HOME/Desktop/New/a.txt" ] && [ ! -e "$HOME/Desktop/a.txt" ]'

# What was done in a window of Files last is taken back here, too: they have one
# list, in which this is as Files writes it.
list=$HOME/.local/state/jinx/undo
hex() { printf %s "$1" | od -An -v -tx1 | tr -d ' \n'; }
wait_for "[ \"\$(grep -c '^done' '$list')\" -gt 1 ]"
echo text > "$HOME/there.txt"
{ cat "$list"; printf 'done\t%s\tmoved %s %s\n' "$(hex 'Move of “there.txt”')" "$(hex "$HOME/here.txt")" "$(hex "$HOME/there.txt")"; } > "$list.new"
mv "$list.new" "$list"
command undo
wait_for '[ -f "$HOME/here.txt" ] && [ ! -e "$HOME/there.txt" ]'
[ -f "$HOME/Desktop/New/a.txt" ] || fail 'more was taken back than the last'

# Space opens a window with what is in the file that is selected, which has the
# keyboard then: an arrow goes to the next, and Space closes it.
echo text > "$HOME/Desktop/a.txt"
wait_for 'differs 1216 74'
key() {
    local number before=()
    for number in $(seq "$2"); do before+=(-p "$(printf 'U%04X' $((0x500 + number)))"); done
    wtype "${before[@]}" -k "$1"
}
closed() { grep -c '^window closed' "$log" || true; }
before_it=$(closed)
"$client" pointer 1216,74 down up
key space 56
wait_for "grep -q '^window io.jinx.Shell 720x556' '$log'"
key Escape 0
wait_for '[ "$(closed)" -gt "$before_it" ]'

# Of a folder it is smaller. It is selected before Space is pressed: what is active
# changes only after the window has closed.
"$client" pointer 1000,500 down up
wait_for 'same 1186 160'
"$client" pointer 1216,186 down up
wait_for 'differs 1186 160'
key space 56
wait_for "grep -q '^window io.jinx.Shell 576x328' '$log'"
key Escape 0

stop
echo 'desktop: active after a press on it, with its menus, another wallpaper from there, Files by a shortcut, the files of the Desktop folder, and what is in one'
