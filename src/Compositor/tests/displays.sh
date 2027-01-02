#!/usr/bin/env bash
# Displays are put where the shell says, in the size and turned as it says, and are so
# again when the same are there; one always stays on, and none is over another. Keyboards
# are read as it says, and as they were last when there is no shell yet.
# usage: displays.sh <program> <client>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here")
STATE_DIRECTORY=$(mktemp -d)
export STATE_DIRECTORY
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/common.sh"
program=$1 client=$2
# <displays as one line> <wishes...>
become() {
    local wanted=$1 said
    shift
    said=$("$client" displays "$@" | sed '1,/^applied/d' | paste -sd ';')
    [ "$said" = "$wanted" ] || fail "'$said' is not '$wanted'"
}
are() {
    local said
    said=$("$client" displays | paste -sd ';')
    [ "$said" = "$1" ] || fail "'$said' is not '$1'"
}

are 'display HEADLESS-1 3 at 0,0 scale 4 turns 0 1280x720'
kill -USR1 "$compositor"
last 'output HEADLESS-2 640x480'
are 'display HEADLESS-1 3 at 0,0 scale 4 turns 0 1280x720;display HEADLESS-2 1 at 1280,0 scale 4 turns 0 640x480'

# To the left of the first, upright and sharper: the whole begins at its corner.
become 'display HEADLESS-1 3 at 240,0 scale 4 turns 0 1280x720;display HEADLESS-2 1 at 0,100 scale 8 turns 1 640x480' \
    'HEADLESS-2 1 -240 100 8 1 640 480 0'
grep -qx 'output HEADLESS-2 640x480, 2 to a unit, turned 90' "$log" || fail 'it is not turned'
# It looks like that, and the second is beside it.
[ "$(grim -t ppm - | head -c 11 | tr '\n' ' ')" = 'P6 3040 1440 ' ] || [ "$(grim -t ppm - | head -c 12 | tr '\n' ' ')" = 'P6 3040 1440' ] || fail 'the whole has another size'

# It is pulled out and comes again.
kill -USR2 "$compositor"
last 'output HEADLESS-2 gone'
are 'display HEADLESS-1 3 at 0,0 scale 4 turns 0 1280x720'
kill -USR1 "$compositor"
wait_for "grep -qx 'output HEADLESS-3 640x480, 2 to a unit, turned 90' '$log'"
are 'display HEADLESS-1 3 at 240,0 scale 4 turns 0 1280x720;display HEADLESS-3 1 at 0,100 scale 8 turns 1 640x480'

# One over the other is beside it. What is no size changes nothing.
become 'display HEADLESS-1 3 at 0,0 scale 4 turns 0 1280x720;display HEADLESS-3 1 at 1280,0 scale 6 turns 0 640x480' \
    'HEADLESS-1 1 0 0 4 0 1280 720 0' 'HEADLESS-3 1 100 100 6 0 640 480 0'
become 'display HEADLESS-1 3 at 0,0 scale 4 turns 0 1280x720;display HEADLESS-3 1 at 1280,0 scale 6 turns 0 640x480' \
    'HEADLESS-3 1 0 0 90 0 640 480 0'

# Off, with a window on it that goes to the other; but not both.
red test.red red
become 'display HEADLESS-1 2 at 0,0 scale 4 turns 0 1280x720;display HEADLESS-3 1 at 0,0 scale 6 turns 0 640x480' \
    'HEADLESS-1 0 0 0 4 0 1280 720 0'
grep -qx 'output HEADLESS-1 gone' "$log" || fail 'it is still on'
become 'display HEADLESS-1 2 at 0,0 scale 4 turns 0 1280x720;display HEADLESS-3 1 at 0,0 scale 6 turns 0 640x480' \
    'HEADLESS-3 0 0 0 6 0 640 480 0'
become 'display HEADLESS-1 3 at 0,0 scale 4 turns 0 1280x720;display HEADLESS-3 1 at 1280,0 scale 4 turns 0 640x480' \
    'HEADLESS-1 1 0 0 4 0 1280 720 0' 'HEADLESS-3 1 1280 0 4 0 640 480 0'

# A window goes with its display to where that is now.
red test.more more
both() { grim -o HEADLESS-1 -t ppm - | sha256sum; grim -o HEADLESS-3 -t ppm - | sha256sum; }
before=$(both)
[ "$(grim -o HEADLESS-1 -t ppm - | tail -c +16 | od -An -v -tx1 | tr -d ' \n' | grep -c ff0000ff0000)" = 1 ] || fail 'no window is on the first'
become 'display HEADLESS-1 3 at 640,0 scale 4 turns 0 1280x720;display HEADLESS-3 1 at 0,30 scale 4 turns 0 640x480' \
    'HEADLESS-3 1 -640 30 4 0 640 480 0'
[ "$(both)" = "$before" ] || fail 'the windows stayed where they were'
become 'display HEADLESS-1 3 at 0,0 scale 4 turns 0 1280x720;display HEADLESS-3 1 at 1280,0 scale 4 turns 0 640x480' \
    'HEADLESS-1 1 0 0 4 0 1280 720 0' 'HEADLESS-3 1 1280 0 4 0 640 480 0'

# The lid is closed: its display is off while there is another, and as it was after that.
kill -URG "$compositor"
wait_for "grep -qx 'the lid is closed' '$log'"
are 'display HEADLESS-1 11 at 0,0 scale 4 turns 0 1280x720;display HEADLESS-3 1 at 0,0 scale 4 turns 0 640x480'
kill -USR2 "$compositor"
wait_for "[ \"\$(grep -c '^output HEADLESS-1 1280x720' '$log')\" = 3 ]"
kill -URG "$compositor"
wait_for "grep -qx 'the lid is open' '$log'"

# Keyboards: what each types, and what a shortcut goes by where there is no Latin letter.
types() { [ "$("$program" --letters "$1" "$2")" = "$3" ] || fail "$1 types $("$program" --letters "$1" "$2")"; }
types us '' 'qwertyuiopasdfghjklzxcvbnm q'
types de '' 'qwertzuiopasdfghjklyxcvbnm q'
types us,fr ',' $'qwertyuiopasdfghjklzxcvbnm q\nazertyuiopqsdfghjklwxcvbn, a'
types ru,us '' $'йцукенгшщзфывапролдячсмить q\nqwertyuiopasdfghjklzxcvbnm q'
types ../../etc '' 'no such layout'
types nowhere '' 'no such layout'
[ "$("$client" keyboard us,de , | paste -sd ';')" = 'layout 0 of 2;layout 1 of 2' ] || fail 'the other layout is not used'
"$client" keyboard nowhere '' > /dev/null
grep -qx 'there is no such keyboard: nowhere  ' "$log" || fail 'a layout that is not there was taken'
[ "$(head -n 1 "$STATE_DIRECTORY/keyboard")" = us,de ] || fail 'the keyboard is not kept'
# So is the login window's, by what the login says, where that is a keyboard.
kept() { printf '%b' "$1" > "$work/kept"; JINX_KEYBOARD=$work/kept "$program" --letters; }
[ "$(kept 'de\n\n\n600\n25\n')" = 'qwertzuiopasdfghjklyxcvbnm q' ] || fail 'the login window types otherwise'
[ "$(kept '../../etc\n\n\n600\n25\n')" = 'qwertyuiopasdfghjklzxcvbnm q' ] || fail 'what is no keyboard was taken'
rm -r "$STATE_DIRECTORY"
stop
echo 'displays: arranged, turned, scaled and remembered, and keyboards as the user has them'
