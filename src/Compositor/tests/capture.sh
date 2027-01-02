#!/usr/bin/env bash
# Pictures of the screen: all of it, a box that is drawn and a window that is pressed,
# without the pointer and what marks them; copied; none of a locked screen; and none
# for a client that is not the shell.
# usage: capture.sh <compositor> <test client>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here" --lock-cgroup "$here")
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/common.sh"
client=$2
mkdir "$work/pictures"
says() { wait_for "grep -qxF '$1' '$work/said-shell'"; }
# <number> <width> <x> <y>: a pixel of a picture, as red, green, blue and alpha.
of() { od -An -tx1 -j $((($4 * $2 + $3) * 4)) -N 4 "$work/pictures/$1" | tr -d ' \n'; }
# <number> <width> <x> <y> <pixel>
is() { [ "$(of "$1" "$2" "$3" "$4")" = "$5" ] || fail "picture $1 has $(of "$1" "$2" "$3" "$4") at $3,$4"; }
ask() { wtype -M logo -M shift "$@" -m shift -m logo; }
escape() { wtype -k Escape; }

"$client" captures "$work/pictures" > "$work/said-shell" 2>&1 &
says ready
part wallpaper 0 15 0 0 -1 0 -1 204060
part screenshot-thumbnail 3 1 200 40 0 0 0 00ff00
foot --app-id=one --title=One --window-size-pixels=400x300 -o colors.background=ff8000 sh -c 'cat > "$0"' "$work/heard" 2> "$work/said-one" &
wait_for 'grep -q "^window one" "$log"'
# As many whole letters as fit, as far from the left as from the top.
read -r width height left <<< "$(sed -n 's/^window one \([0-9]*\)x\([0-9]*\) at /\1 \2 /p' "$log" | tail -n 1)"
top=$left
middle=$((left + 200)),$((top + 200))
wait_for "shows $((left + 200)) $((top + 200)) ff8000"
wait_for 'shows 640 10 00ff00'

# All of it, but for what the shell has over it for this.
"$client" pointer "$middle"
ask 3
says 'captured 1 for 1: 1280x720 at 120 of HEADLESS-1'
says 'ended 1'
is 1 1280 $((left + 200)) $((top + 200)) ff8000ff
is 1 1280 5 700 204060ff
is 1 1280 640 10 204060ff
# Where the pointer is, there is nothing of it.
for x in $(seq -12 12); do is 1 1280 $((left + 200 + x)) $((top + 200)) ff8000ff; done
shows 640 10 00ff00 || fail 'the thumbnail is gone'

# A box, in which neither the tint nor the edge is. What is under it hears nothing.
ask 4
says 'asked for 2'
mkfifo "$work/hold"
"$client" pointer $((left - 40)),$((top + 50)) down by150,100 wait up < "$work/hold" > "$work/said-pointer" 2>&1 &
exec 3> "$work/hold"
wait_for "! shows $((left + 50)) $((top + 100)) ff8000"
wtype typed
echo >&3
exec 3>&-
says 'captured 2 for 2: 150x100 at 120 of HEADLESS-1'
says 'ended 2'
is 2 150 0 0 204060ff
# The window casts a shadow on this.
[ "$(of 2 150 39 99)" != ff8000ff ] || fail "the box is not where it was drawn"
is 2 150 40 99 ff8000ff
is 2 150 149 99 ff8000ff
wait_for "shows $((left + 50)) $((top + 100)) ff8000"

# Space goes to windows: this one, with a shadow, and nothing where it is not.
ask 4
wait_for "[ \"\$(grep -c 'asked for 2' '$work/said-shell')\" = 2 ]"
wtype -k space
"$client" pointer "$middle"
wait_for "! shows $((left + 200)) $((top + 200)) ff8000"
"$client" pointer "$middle" down up
says "captured 3 for 3: $((width + 80))x$((height + 80)) at 120 of HEADLESS-1"
is 3 $((width + 80)) 240 240 ff8000ff
is 3 $((width + 80)) 0 0 00000000
[ "$(of 3 $((width + 80)) 240 $((height + 50)) | cut -c1-6)" = 000000 ] && [ "$(of 3 $((width + 80)) 240 $((height + 50)))" != 00000000 ] || fail 'the window has no shadow'
# Its corner is round: what is there is the shadow's.
[ "$(of 3 $((width + 80)) 40 40 | cut -c1-6)" = 000000 ] || fail 'the corner is not round'

# Given up, and asked for again while it goes on.
ask 4
wait_for "[ \"\$(grep -c 'asked for 2' '$work/said-shell')\" = 3 ]"
ask 4
escape
says 'ended 4'
wait_for "shows $((left + 200)) $((top + 200)) ff8000"
[ "$(grep -c 'asked for 2' "$work/said-shell")" = 3 ] || fail 'a key was heard while the user picks'
[ ! -e "$work/pictures/4" ] || fail 'there is a picture of what was given up'
# The keys and the pointer are the window's again, which has heard none of that.
wtype after -k Return
wait_for "[ \"\$(cat '$work/heard')\" = after ]"

ask 5
says 'asked for 0'
# What is to be copied is there for who pastes.
wtype -M logo -M shift -M ctrl 3 -m ctrl -m shift -m logo
says 'asked for 1 to copy'
# A window hears of it while there is a keyboard, and that of wtype goes with it.
mkdir "$work/pasted"
wtype -s 600000 & typist=$!
"$client" pastes paster "$work/pasted" > "$work/said-paster" 2>&1 &
paster=$!
wait_for "[ \"\$(cat '$work/pasted/image_png' 2> /dev/null)\" = 'a picture' ]"
kill "$paster" "$typist"

# Not of a locked screen, whoever asks.
"$client" lock 102030 > "$work/said-lock" 2>&1 &
wait_for "grep -q '^locked' '$work/said-lock'"
ask 3
ask 4
ask 5
wtype x
wait_for "grep -q '^key ' '$work/said-lock'"
[ ! -e "$work/pictures/4" ] && [ "$(grep -c '^asked' "$work/said-shell")" = 6 ] || fail 'the locked screen was captured'
stop

# Who is not the shell can neither ask for one, nor is there another way.
export XDG_RUNTIME_DIR=$work/other
mkdir -p "$XDG_RUNTIME_DIR"
"$1" > "$work/other/log" 2>&1 &
compositor=$!
wait_for 'grep -q "^socket" "$work/other/log"'
WAYLAND_DISPLAY=$(sed -n 's/^socket //p' "$work/other/log")
offered=$(WAYLAND_DISPLAY=$WAYLAND_DISPLAY "$client" globals)
case $offered in
    *jinx_desktop_v1* | *screencopy* | *image_copy* | *dmabuf_export* | *capture*) fail "a client is offered: $offered" ;;
    *wl_compositor*) ;;
    *) fail "a client is offered nothing: $offered" ;;
esac
kill "$compositor"
wait "$compositor"
rm -rf "$work"
echo 'capture: screens, boxes and windows, for the shell alone and while nothing is locked'
