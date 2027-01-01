#!/usr/bin/env bash
# The dock: it opens what is not running, goes to what is, brings back what is
# minimized, and lets everything beside it through to the windows.
# usage: dock.sh <compositor> <shell> <folder of pictures> <compositor's test client> <jinx-settings>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here")
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/../../Compositor/tests/common.sh"
# shellcheck source=src/Shell/tests/bus.sh
. "$(dirname "$0")/bus.sh"
client=$4
says() { wait_for "grep -q '$2' '$work/said-$1'"; }
logs() { wait_for "grep -q '$1' '$log'"; }
# <x> <y> <color>: the screen is that there.
is() { wait_for "shot now; [ \"\$(pixel now $1 $2)\" = $3 ]"; }

# A user who took Downloads out of the dock, until the end.
export HOME=$work/home
mkdir -p "$HOME/.config/jinx"
: > "$HOME/.config/jinx/dock-folders"
mkdir "$work/applications" "$work/state"
start_settings "$5"
for one in 'Blue 0000ff' 'Lime 00ff00'; do
    contents="$work/applications/${one% *}.app/Contents"
    mkdir -p "$contents"
    printf '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 8 8"><rect width="8" height="8" fill="#%s"/></svg>' \
        "${one#* }" > "$contents/icon.svg"
    printf '{"schema":"jinx.bundle/1","identifier":"io.jinx.%s","name":"%s","version":"1","entryPoint":"Contents/icon.svg","icon":"Contents/icon.svg"}' \
        "${one% *}" "${one% *}" > "$contents/Info.json"
done
# In place of systemd: says what is to be opened.
serve() {
    python3 -c '
import socket, sys
server = socket.socket(socket.AF_UNIX)
server.bind(sys.argv[1])
server.listen()
print("listening", flush=True)
while True:
    line = server.accept()[0].makefile().readline()
    print("opened", line.split("/")[-1].split(".app")[0], flush=True)
' "$work/open" > "$work/said-open" 2>&1 &
    says open '^listening'
}
run() {
    STATE_DIRECTORY=$work/state "$shell_program" --pictures "$pictures" --wallpaper harbor --time 12:00 \
        --applications "$work/applications" --socket "$work/open" >> "$work/said-shell" 2>&1 &
    shell=$!
}
shell_program=$2 pictures=$3
run
says shell '^dock on HEADLESS-1'
# Two of 56 in the order of the alphabet, then the line and the Trash: in the
# middle of the bottom together.
is 577 682 0000ff
is 633 682 00ff00

# Asked for by the socket. Where nobody listens, that is only said.
"$client" pointer 577,682 down up 640,300
says shell '^cannot open io.jinx.Blue'
serve
"$client" pointer 633,682 down up 640,300
says open '^opened Lime'
says shell '^opened io.jinx.Lime'

# Two windows of it: a click brings the last one forward, and no other opens.
foots=()
for name in one two; do
    foot --app-id=io.jinx.Lime --title="$name" --window-size-pixels=500x300 sh -c "read line; echo \"\$line\" > $work/$name" 2> "$work/said-$name" &
    foots+=($!)
    says shell '^menus of io.jinx.Lime'
    wait_for '[ "$(grep -c "^window io.jinx.Lime [0-9]" "$log")" = '"$([ "$name" = one ] && echo 1 || echo 2)"' ]'
done
is 633 682 00ff00
wtype -M logo m -m logo
logs '^window io.jinx.Lime minimized'
# Its tile is the third, behind the line, and is smaller.
is 674 682 00ff00
is 549 682 0000ff
"$client" pointer 674,682 down up 640,300
logs '^window io.jinx.Lime restored'
is 577 682 0000ff
wtype 'back again' -k Return
wait_for '[ -e "$work/two" ]'
[ "$(cat "$work/two")" = 'back again' ] || fail 'the window that was brought back does not get what is typed'
[ "$(grep -c '^opened' "$work/said-open")" = 1 ] || fail 'another was opened'

# Its window has room above the dock, where a click is not the dock's.
"$client" window > "$work/said-window" 2>&1 & window=$!
says window '^drawn 300x200'
wait_for 'grep -q "^window ? 300x200 at" "$log"'
at=$(sed -n 's/^window ? 300x200 at \([0-9]*\)$/\1/p' "$log")
"$client" pointer "$((at + 100)),$((at + 28 + 10))" down 200,450 up 200,600 down up
logs '^window ? moved to'
says window '^button 272 0'
says window '^at 100,160'
# Nor is one on the dock the window's, whose tile makes three of them.
is 549 682 0000ff
clicks=$(grep -c '^button' "$work/said-window")
"$client" pointer 200,460 down 612,600 up 549,682 down up
says open '^opened Blue'
[ "$(grep -c '^button' "$work/said-window")" -le "$((clicks + 2))" ] || fail 'the window behind the dock was clicked'

kill -KILL "$window"
"$client" pointer 640,300
is 577 682 0000ff

# The first of two dragged behind the second. It stays so in the next shell.
"$client" pointer 577,682 down 590,682 615,682 633,682 655,682 up 640,100
is 577 682 00ff00
is 633 682 0000ff
kept dock.applications $'io.jinx.Lime\nio.jinx.Blue'
# What is changed elsewhere is so here at once, and what is forgotten as it was.
"$settings" write io.jinx.Shell dock.applications io.jinx.Blue io.jinx.Lime
is 577 682 0000ff
"$settings" write io.jinx.Shell dock.applications io.jinx.Lime io.jinx.Blue
is 577 682 00ff00
"$settings" reset io.jinx.Shell dock.applications
is 577 682 0000ff
"$settings" write io.jinx.Shell dock.applications io.jinx.Lime io.jinx.Blue
is 577 682 00ff00
kill "$shell"
wait "$shell" 2> /dev/null || true
wait_for 'shot now; [ "$(pixel now 577 682)" != 00ff00 ]'
run
is 577 682 00ff00
is 633 682 0000ff

# Its last window closes, and it is chosen before the shell has heard of that:
# it is opened all the same.
kill -STOP "$shell"
shot lit
closed=$(grep -c '^window closed' "$log")
kill "${foots[0]}"
wait_for '[ "$(grep -c "^window closed" "$log")" -gt '"$closed"' ]'
"$client" pointer 577,682 down up 640,300
kill -CONT "$shell"
wait_for '[ "$(grep -c "^opened Lime" "$work/said-open")" = 2 ]'

# One that has only an item in the bar runs in the background: the dot below its
# tile is dimmer than that of one with a window, and Quit ends its process.
# The dot of the window that closed is to be out before it is what "bare" means.
wait_for 'shot bare; [ "$(pixel bare 577 682)" = 00ff00 ] && [ "$(pixel bare 577 710)" != "$(pixel lit 577 710)" ]'
dot() { wait_for 'shot now; [ "$(pixel now 577 710)" '"$1"' "$(pixel bare 577 710)" ]'; }
mkdir "$work/applications/Lime.app/Contents/Bin"
cp "$client" "$work/applications/Lime.app/Contents/Bin/lime"
"$work/applications/Lime.app/Contents/Bin/lime" status > "$work/said-lime" 2>&1 & item=$!
says shell '^status items: 1'
dot '!='
dim=$(pixel now 577 710)
foot --app-id=io.jinx.Lime --window-size-pixels=500x300 2> "$work/said-window" & window=$!
wait_for 'shot now; [ "$(pixel now 577 710)" != "$dim" ] && [ "$(pixel now 577 710)" != "$(pixel bare 577 710)" ]'
kill "$window"
wait_for 'shot now; [ "$(pixel now 577 710)" = "$dim" ]'
# As large as it gets first: its menu is above it.
"$client" pointer 577,682
is 577 624 00ff00
"$client" pointer 577,682 down2 up2
wait_for 'shot now; [ "$(pixel now 655 590)" != "$(pixel bare 655 590)" ]'
"$client" pointer 577,590
is 655 590 0071e3
"$client" pointer 577,590 down up 640,300
wait_for '! kill -0 $item 2>/dev/null'
dot '='

# A menu goes when something else is pressed: the dock no longer has the
# keyboard then, so there has to be one.
wtype -s 60000 &
wait_for 'shot bare; [ "$(pixel bare 577 682)" = 00ff00 ]'
"$client" pointer 577,682 down2 up2
wait_for 'shot menu; [ "$(pixel menu 577 600)" != "$(pixel bare 577 600)" ]'
"$client" pointer 1000,200 down up
wait_for 'shot now; [ "$(pixel now 577 600)" = "$(pixel bare 577 600)" ]'

# A frame that takes long is no time that the button was held: a click whose
# release is only read after it opens all the same, and no menu.
mkfifo "$work/hold"
"$client" pointer 577,682 down wait up 640,300 < "$work/hold" & clicks=$!
exec 9> "$work/hold"
sleep 0.1
kill -STOP "$shell"
sleep 0.8
echo >&9
wait "$clicks"
exec 9>&-
kill -CONT "$shell"
wait_for '[ "$(grep -c "^opened Lime" "$work/said-open")" = 3 ]'

# One who changed nothing has Downloads beside the Trash. A click has what is in it
# come up above it, and another opens that.
kill "$shell"
wait "$shell" 2> /dev/null || true
wait_for 'shot now; [ "$(pixel now 577 682)" != 00ff00 ]'
rm "$HOME/.config/jinx/dock-folders"
run
wait_for '[ -d "$HOME/Downloads" ]'
ln -s "$work/applications/Blue.app" "$HOME/Downloads/"
is 549 682 00ff00
sleep_for_picture() { if [ -n "${PICTURE:-}" ]; then sleep 1; grim "$PICTURE-$1.png"; fi; }
# Two applications, the line, Downloads and the Trash.
wait_for 'shot closed; [ "$(pixel closed 674 682)" != "$(pixel closed 674 640)" ]'
"$client" pointer 674,682 down up
wait_for 'shot now; [ "$(pixel now 674 606)" != "$(pixel closed 674 606)" ]'
sleep_for_picture fan
"$client" pointer 1000,200 down up
wait_for 'shot now; [ "$(pixel now 674 606)" = "$(pixel closed 674 606)" ]'
"$client" pointer 674,682 down up
wait_for 'shot now; [ "$(pixel now 674 606)" != "$(pixel closed 674 606)" ]'
# Only what is out of the tile takes a click: the lower one and the arrow above it
# are as high as they are only once they are at their places. (That nothing moves
# for a while may also be a shell that is slow.)
there='shot now'
for y in 590 621 532 564; do there="$there && [ \"\$(pixel now 674 $y)\" != \"\$(pixel closed 674 $y)\" ]"; done
wait_for "$there"
opened=$(grep -c '^opened Blue' "$work/said-open")
"$client" pointer 674,606 down up
wait_for '[ "$(grep -c "^opened Blue" "$work/said-open")" -gt "$opened" ]'
wait_for 'shot now; [ "$(pixel now 674 606)" = "$(pixel closed 674 606)" ]'

# One that is deleted is gone from the dock, and there again once it is back.
is 605 682 0000ff
mv "$work/applications/Blue.app" "$work/"
says shell '^applications: 1'
wait_for 'shot now; [ "$(pixel now 605 682)" != 0000ff ]'
cp -R "$work/Blue.app" "$work/applications/"
is 549 682 00ff00
is 605 682 0000ff

stop
echo 'dock: opened, switched, brought back, moved, kept, with what is in a folder, and out of the way'
