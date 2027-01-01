#!/usr/bin/env bash
# The dock as the settings have it: at a side, as large as is wanted, hiding; what
# an application says on its tile; and files of another program let go over one.
# usage: dock-settings.sh <compositor> <shell> <folder of pictures> <jinx-settings> <compositor's test client>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here")
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/../../Compositor/tests/common.sh"
settings=$4 client=$5
says() { wait_for "grep -q '$2' '$work/said-$1'"; }
# <x> <y> <color>
is() { wait_for "shows $1 $2 $3"; }
isnt() { wait_for "hides $1 $2 $3"; }
set_to() { "$settings" write io.jinx.Desktop "$1" "$2"; }

export HOME=$work/home
mkdir -p "$HOME/.config/jinx" "$work/state"
: > "$HOME/.config/jinx/dock-folders"
for one in 'Blue 0000ff txt' 'Lime 00ff00 png'; do
    read -r name color kind <<< "$one"
    contents="$work/applications/$name.app/Contents"
    mkdir -p "$contents"
    printf '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 8 8"><rect width="8" height="8" fill="#%s"/></svg>' \
        "$color" > "$contents/icon.svg"
    printf '{"schema":"jinx.bundle/1","identifier":"io.jinx.%s","name":"%s","version":"1","entryPoint":"Contents/icon.svg","icon":"Contents/icon.svg","documentTypes":[{"name":"Its","extensions":["%s"]}]}' \
        "$name" "$name" "$kind" > "$contents/Info.json"
done

unset DBUS_SESSION_BUS_ADDRESS
dbus-daemon --session --nofork --nopidfile --address="unix:path=$XDG_RUNTIME_DIR/bus" > "$work/said-bus" 2>&1 &
wait_for '[ -S "$XDG_RUNTIME_DIR/bus" ]'
"$settings" > "$work/said-settings" 2>&1 &
# Refused until there is one that answers.
wait_for '"$settings" write io.jinx.Desktop dock.position bottom > "$work/said-first" 2>&1'
python3 -c '
import socket, sys
server = socket.socket(socket.AF_UNIX)
server.bind(sys.argv[1])
server.listen()
print("listening", flush=True)
while True:
    print("opened", server.accept()[0].makefile().read().replace("\n", " ").replace("\0", " "), flush=True)
' "$work/open" > "$work/said-open" 2>&1 &
says open '^listening'
STATE_DIRECTORY=$work/state "$2" --pictures "$3" --wallpaper harbor --time 12:00 \
    --applications "$work/applications" --socket "$work/open" > "$work/said-shell" 2>&1 &
says shell '^dock on HEADLESS-1'
# Two of 56, the line and the Trash, in the middle of the bottom.
is 577 682 0000ff
is 633 682 00ff00

# It answers on the bus, where applications say what is on their tile.
wait_for 'dbus-send --session --print-reply --dest=io.jinx.Dock /io/jinx/Dock org.freedesktop.DBus.Introspectable.Introspect > "$work/said-dock" 2>&1'
grep -q 'method name="Show"' "$work/said-dock" || fail 'the dock does not answer on the bus'

# Files that another program drags are for what opens them, and for the Trash.
echo a > "$work/a.txt"
"$client" requests files "$work/a.txt" > "$work/said-files" 2>&1 & files=$!
says files '^shown'
wait_for 'grep -q "^window files 300x200 at" "$log"'
at=$(sed -n 's/^window files 300x200 at \([0-9]*\)$/\1/p' "$log")
# The window has a tile too, so that the others are further to the left. Let go
# once the first is lit, which says that it takes them. Not across the desktop, which
# refuses them and would end the drag: https://github.com/SableLang/Platform/issues/2182
is 543 682 0000ff
mkfifo "$work/hold"
"$client" pointer "$((at + 100)),$((at + 100))" down "$((at + 120)),$((at + 120))" 543,682 wait up < "$work/hold" &
exec 9> "$work/hold"
isnt 543 682 0000ff
echo >&9
exec 9>&-
says files '^files given'
wait_for 'grep -q "^opened .*Blue.app.*a\.txt" "$work/said-open"'
kill "$files"
"$client" pointer 640,300

# At the left, below each other around the middle of what the bar leaves.
shot now
corner=$(pixel now 2 2)
set_to dock.position left
says shell '^dock at the left'
isnt 577 682 0000ff
is 38 331 0000ff
is 38 387 00ff00
# The bar is above it, as wide as the screen: the corner looks as it did.
wait_for 'shot now; [ "$(pixel now 2 2)" = "$corner" ]'
"$client" pointer 38,387 down up 640,300
wait_for 'grep -q "^opened .*Lime.app" "$work/said-open"'
set_to dock.position right
is 1242 331 0000ff
is 1242 387 00ff00
isnt 38 331 0000ff

# As large as is wanted.
set_to dock.size 80
is 1230 302 0000ff
is 1210 302 0000ff

# One that hides is seen with the pointer at its edge.
set_to dock.hiding true
isnt 1230 302 0000ff
"$client" pointer 1279,360
is 1230 302 0000ff
"$client" pointer 640,300
isnt 1230 302 0000ff

# Over a window that has the whole screen as well, whose tile makes four of them.
set_to dock.hiding false
set_to dock.size 56
foot --fullscreen --app-id=full --override=colors.background=123456 2> "$work/said-foot" &
is 1242 277 123456
"$client" pointer 1279,360
is 1242 277 0000ff
"$client" pointer 640,300
is 1242 277 123456
stop
echo 'dock-settings: at every edge, as large as wanted, hidden and found again, and given files'
