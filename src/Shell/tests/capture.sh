#!/usr/bin/env bash
# Pictures of the screen by the keys: of all of it, of a box, chosen in the bar, in the
# corner for a while, and copied. And another program's, for which the user is asked
# each time, by the name of who it is and not of who it says.
# usage: capture.sh <compositor> <shell> <folder of pictures> <jinx-settings> <compositor's test client>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here" --lock-cgroup "$here")
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/../../Compositor/tests/common.sh"
tests=$(realpath "$(dirname "$0")/../../Settings/tests")
settings=$4 client=$5
says() { wait_for "grep -q '$1' '$work/said-shell'"; }
# <pattern> <times>
times() { wait_for "[ \"\$(grep -c '$1' '$work/said-shell')\" = $2 ]"; }
keys() { wtype -M logo -M shift "$@" -m shift -m logo; }
# Always beside this, as the program itself, so that it can be stopped.
ask() { exec python3 "$tests/ask.py" Screenshot '' "$@"; }

export HOME=$work/home XDG_CONFIG_HOME=$work/home/.config
mkdir -p "$HOME/Desktop" "$work/state" "$work/applications/Mail.app/Contents"
contents=$work/applications/Mail.app/Contents
printf '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 8 8"><rect width="8" height="8" fill="#ff00ff"/></svg>' > "$contents/icon.svg"
printf '{"schema":"jinx.bundle/1","identifier":"org.example.Mail","name":"Mail","version":"1","entryPoint":"Contents/icon.svg","icon":"Contents/icon.svg"}' > "$contents/Info.json"
export DBUS_SESSION_BUS_ADDRESS=unix:path=$XDG_RUNTIME_DIR/bus
dbus-daemon --session --nofork --nopidfile --address="$DBUS_SESSION_BUS_ADDRESS" > "$work/said-bus" 2>&1 &
wait_for '[ -S "$XDG_RUNTIME_DIR/bus" ]'
portal() {
    : > "$work/said-settings"
    "$settings" > "$work/said-settings" 2>&1 &
    portal=$!
    wait_for 'grep -q "the desktop is" "$work/said-settings"'
}
portal
STATE_DIRECTORY=$work/state "$2" --pictures "$3" --wallpaper harbor --time 12:00 \
    --applications "$work/applications" --socket "$work/open" > "$work/said-shell" 2>&1 &
says '^bar on'
says '^notifications are answered for'
wait_for 'gdbus wait --session --timeout 5 io.jinx.Capture'
# As it is with nothing of ours on it: harbor at noon, all of it.
says '^wallpaper harbor'
wait_for 'shot bare; [ "$(pixel bare 640 585)" = 205f74 ]'

# The whole of it, which is then in the corner, and by itself no longer.
keys 3
says '^captured Screenshot 2026-12-29 at 12.00.00.png$'
file="$HOME/Desktop/Screenshot 2026-12-29 at 12.00.00.png"
size() { python3 -c 'import struct, sys; print(*struct.unpack(">II", open(sys.argv[1], "rb").read()[16:24]))' "$1"; }
[ "$(size "$file")" = '1280 720' ] || fail 'the picture has another size'
white() { shot now; [ "$(pixel now 1150 586)" = ffffff ]; }
wait_for white
cp "$work/now.ppm" "${PICTURE:-$work/corner}.ppm"
wait_for '! white'

# What is in the corner is not in the next, and a name that is taken is not.
keys 3
times '^captured' 2
wait_for white
keys 3
times '^captured' 3
[ -f "$HOME/Desktop/Screenshot 2026-12-29 at 12.00.00 3.png" ] || fail 'the third has another name'

# A box.
keys 4
wait_for "grep -q '^a region is picked' '$log'"
"$client" pointer 300,300 down 420,380 up
times '^captured' 4
[ "$(size "$HOME/Desktop/Screenshot 2026-12-29 at 12.00.00 4.png")" = '120 80' ] || fail 'the box has another size'

# Chosen in the bar: that has the keys, and Return takes what is marked.
keys 5
says '^what to capture is chosen'
wait_for 'shot now; [ "$(pixel now 640 585)" != "$(pixel bare 640 585)" ]'
cp "$work/now.ppm" "${PICTURE:-$work/bar}-bar.ppm"
wtype -k Escape
wait_for 'shot now; [ "$(pixel now 640 585)" = "$(pixel bare 640 585)" ]'

# Copied, it is nowhere among the user's files.
mkdir "$work/pasted"
wtype -M logo -M shift -M ctrl 3 -m ctrl -m shift -m logo
says '^the picture was copied'
wtype -s 600000 & typist=$!
"$client" pastes paster "$work/pasted" > "$work/said-paster" 2>&1 & paster=$!
wait_for '[ -s "$work/pasted/image_png" ]'
wait_for '[ "$(size "$work/pasted/image_png" 2> /dev/null)" = "1280 720" ]'
kill "$paster" "$typist"
[ "$(find "$HOME/Desktop" -type f | wc -l)" = 4 ] || fail 'what was copied is on the desktop'

# Another program: the user is asked, and Escape is a no.
ask jinx-application=org.example.Mail > "$work/said-first" 2>&1 & first=$!
says 'whether The program “python3.*” may capture the screen is asked'
! grep -q 'whether “Mail”' "$work/said-shell" || fail 'it was believed whom it said it was'
wait_for 'shot now; [ "$(pixel now 20 400)" != "$(pixel bare 20 400)" ]'
cp "$work/now.ppm" "${PICTURE:-$work/question}-question.ppm"
[ "$(find "$HOME/.cache/jinx/captures" -type f | wc -l)" = 1 ] || fail 'a picture was taken before the answer'
wtype -k Return
wtype -k Escape
wait "$first"
[[ "$(cat "$work/said-first")" == *'answered 1' ]] || fail "a no was answered with: $(cat "$work/said-first")"

# Who takes its question back is not asked about any more.
ask handle_token=mine > "$work/said-second" 2>&1 & second=$!
times 'may capture the screen is asked' 2
wait_for 'shot now; [ "$(pixel now 20 400)" != "$(pixel bare 20 400)" ]'
kill "$second"
wait_for 'shot now; [ "$(pixel now 20 400)" = "$(pixel bare 20 400)" ]'

# The gate is believed: here that is Python.
# A portal that ends asks for nothing any more either.
ask > "$work/said-lost" 2>&1 &
times 'may capture the screen is asked' 3
wait_for 'shot now; [ "$(pixel now 20 400)" != "$(pixel bare 20 400)" ]'
kill "$portal"; wait "$portal" 2> /dev/null || true
JINX_GATE=$(python3 -c 'import os; print(os.readlink("/proc/self/exe"))')
export JINX_GATE
wait_for 'shot now; [ "$(pixel now 20 400)" = "$(pixel bare 20 400)" ]'
portal
ask jinx-application=org.example.Mail > "$work/said-third" 2>&1 & third=$!
says '^whether “Mail” may capture the screen is asked'
wait_for 'shot now; [ "$(pixel now 20 400)" != "$(pixel bare 20 400)" ]'
# Allow is below the other.
"$client" pointer "${ALLOW:-640,460}" down up
says '^“Mail” may capture the screen'
wait "$third"
link=$(sed -n 's/^answered 0 //p' "$work/said-third")
link=$(python3 -c 'import sys, urllib.parse; print(urllib.parse.unquote(sys.argv[1]))' "$link")
[ "$(size "${link#file://}")" = '1280 720' ] || fail "a yes was answered with: $(cat "$work/said-third")"
[ "$(find "$HOME/Desktop" -type f | wc -l)" = 4 ] || fail 'the picture for another is on the desktop'

# And at the shell itself nobody gets one, whatever they say.
if gdbus call --session -d io.jinx.Capture -o /io/jinx/Capture -m io.jinx.Capture.Take 9 org.example.Mail Mail false > "$work/said-direct" 2>&1; then fail 'the shell answered someone who is not the portal'; fi
grep -q AccessDenied "$work/said-direct" || fail 'the shell refused for another reason'
[ "$(grep -c 'is asked$' "$work/said-shell")" = 4 ] || fail 'someone who is not the portal had the user asked'
stop
echo 'capture: by the keys, and for others with a yes'
