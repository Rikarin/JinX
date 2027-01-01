#!/usr/bin/env bash
# The control center: each tile changes the real thing, and shows what was changed
# elsewhere. What plays is there for as long as something does.
# usage: controls.sh <compositor> <shell> <folder of pictures> <jinx-settings> <compositor's test client>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here")
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/../../Compositor/tests/common.sh"
settings=$4 client=$5 tests=$(dirname "$0")
says() { wait_for "grep -q '$2' '$work/said-$1'"; }
set_to() { "$settings" write "$@"; }
is_set() { wait_for "[ \"\$('$settings' read $1 $2)\" = '$3' ]"; }
is() { wait_for "shows $1 $2 $3"; }
isnt() { wait_for "hides $1 $2 $3"; }
press() { "$client" pointer "$1" down up 640,500; }
# The blue left of the sign of a thing that is on.
blue=0071e3 quiet=977,76 dark=977,142 dock=1130,142 art=996,212

export HOME=$work/home
mkdir -p "$HOME" "$work/state"
python3 - "$work/my art.png" <<'P'
import struct, sys, zlib
part = lambda kind, its: struct.pack('>I', len(its)) + kind + its + struct.pack('>I', zlib.crc32(kind + its))
open(sys.argv[1], 'wb').write(b'\x89PNG\r\n\x1a\n' + part(b'IHDR', struct.pack('>IIBBBBB', 8, 8, 8, 2, 0, 0, 0))
                              + part(b'IDAT', zlib.compress((b'\0' + b'\xff\x00\xff' * 8) * 8)) + part(b'IEND', b''))
P
unset DBUS_SESSION_BUS_ADDRESS
dbus-daemon --session --nofork --nopidfile --address="unix:path=$XDG_RUNTIME_DIR/bus" > "$work/said-bus" 2>&1 &
wait_for '[ -S "$XDG_RUNTIME_DIR/bus" ]'
"$settings" > "$work/said-settings" 2>&1 &
wait_for '"$settings" write io.jinx.Desktop appearance light > "$work/said-first" 2>&1'
STATE_DIRECTORY=$work/state "$2" --pictures "$3" --wallpaper harbor --time 12:00 > "$work/said-shell" 2>&1 &
says shell '^notifications are answered for'
says shell '^bar on'
# Nothing plays yet: there is no tile for it, and the wallpaper is where it would be.
press 1120,14
says shell '^control center on'
isnt ${quiet/,/ } $blue
isnt ${dock/,/ } $blue

# Each does the real thing, which the settings say, and shows that it is so.
press 1000,76
is_set io.jinx.Notifications do-not-disturb true
is ${quiet/,/ } $blue
press 1140,142
is_set io.jinx.Desktop dock.hiding true
says shell '^dock at .*, hiding'
is ${dock/,/ } $blue
press 1000,142
is_set io.jinx.Desktop appearance dark
is ${dark/,/ } $blue

# What is changed elsewhere is seen in it.
set_to io.jinx.Desktop appearance light
isnt ${dark/,/ } $blue
set_to io.jinx.Notifications do-not-disturb false
isnt ${quiet/,/ } $blue
set_to io.jinx.Desktop dock.hiding false
isnt ${dock/,/ } $blue

# What plays comes, with its picture, does as it is told and goes.
mkfifo "$work/told"
DBUS_SESSION_BUS_ADDRESS=unix:path=$XDG_RUNTIME_DIR/bus "$tests/player.py" Jukebox Harbor "$work/my%20art.png" < "$work/told" > "$work/said-player" 2>&1 &
exec 9> "$work/told"
says player '^plays'
is ${art/,/ } ff00ff
press 1205,212
says player '^told to Pause'
# Once it has paused, the same place plays.
wait_for 'press 1205,212; grep -q "^told to Play" "$work/said-player"'
press 1235,212
says player '^told to Next'
exec 9>&-
isnt ${art/,/ } ff00ff

# A press beside it closes it, as the clock does, whose own opens.
press 300,300
says shell '^control center closed'
press 1120,14
wait_for '[ "$(grep -c "^control center on" "$work/said-shell")" = 2 ]'
press 1200,14
says shell '^notification center on'
wait_for '[ "$(grep -c "^control center closed" "$work/said-shell")" = 2 ]'
stop
echo 'controls: each tile does the real thing and follows it; what plays comes and goes'
