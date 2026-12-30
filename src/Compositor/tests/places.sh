#!/usr/bin/env bash
# A window is where it was, and as large, after its application, the compositor
# or a screen was gone.
# usage: places.sh <program> <client>
set -euo pipefail
# shellcheck disable=SC2154
kept=$(mktemp -d)
export STATE_DIRECTORY=$kept
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/common.sh"
client=$2
shown() { grep "^window $1 [0-9]*x" "$log" | tail -n 1; }
gone() { wait_for 'grep -q "^window closed, 0 left" <(tail -n 1 "$log")'; }

red one one
[ "$(shown one)" = 'window one 300x200 at 48' ] || fail "it was opened elsewhere: $(shown one)"
# Moved by its bar, and drawn out by its corner.
"$client" pointer 148,60 down 300,300 up
last 'window one moved to 200,288'
"$client" pointer 501,489 down 601,589 up
drawn one 400x300
wait_for "grep -q '	400	300	' '$kept/windows'"
"$client" pointer 214,302 down up
gone
red one again 2
[ "$(shown one)" = 'window one 400x300 at 200' ] || fail "it is not where it was: $(shown one)"
# Another of it is beside it, and one of another application where any would be.
red one beside 3
[ "$(shown one)" = 'window one 400x300 at 236' ] || fail "the second is not beside the first: $(shown one)"
red other other
[ "$(shown other)" = 'window other 300x200 at 84' ] || fail "another has the place of the first: $(shown other)"
wtype -M ctrl -M alt -k Left -m alt -m ctrl
last 'window other left'

# The system's own question is in the middle, also after it was moved.
red io.jinx.Open asked
[ "$(shown io.jinx.Open)" = 'window io.jinx.Open 300x200 at 490' ] || fail "it is not in the middle: $(shown io.jinx.Open)"
"$client" pointer 600,272 down 300,300 up
last 'window io.jinx.Open moved to 190,288'
kill $!
last 'window closed, 3 left'
red io.jinx.Open again 2
[ "$(shown io.jinx.Open)" = 'window io.jinx.Open 300x200 at 490' ] || fail "it is where it was left: $(shown io.jinx.Open)"
kill $!
last 'window closed, 3 left'

# The same with another compositor.
kill "$compositor"
wait "$compositor" || true
grep -q 'one' "$kept/windows" || fail 'nothing is kept'
echo 'nonsense	1	2' >> "$kept/windows"
"$1" --testing > "$log" 2>&1 &
compositor=$!
wait_for 'grep -q "^socket" "$log"'
WAYLAND_DISPLAY=$(sed -n 's/^socket //p' "$log")
red other other
drawn other 640x720
wtype -M ctrl -M alt -k Down -k Down -m alt -m ctrl
last 'window other back in its place'
drawn other 300x200
wait_for 'shows 90 90 ff0000'
"$client" pointer 98,98 down up
gone

# A window that has the size it had last, and then makes itself another, keeps
# that one when all it is told is that another is active.
red one own
own=$!
at=$(shown one | sed 's/.* at //')
[ "$(shown one)" = "window one 400x300 at $at" ] || fail "it is not as large as it was: $(shown one)"
"$client" pointer $((at + 200)),$(($(awk -F '	' '$1 == "one" { print $7 }' "$kept/windows" | tail -n 1) + 200)) down3 up3
drawn own 450x350
told=$(grep -c '^drawn' "$work/said-own")
red other back 2
wait_for "[ \"\$(grep -c '^drawn' '$work/said-own')\" -gt $told ]"
drawn own 450x350
kill "$own" $!
gone

# On a screen that is pulled out and plugged in again. The pointer's places are
# of 1280, and the screens are 1920 wide.
kill -USR1 "$compositor"
wait_for 'grep -q "^output HEADLESS-2" "$log"'
red far far
at=$(shown far | sed 's/.* at //')
"$client" pointer 128,$((at + 12)) down 800,200 1066,200 up
wait_for 'grep -q "^window far moved" "$log"'
place=$(sed -n 's/^window far moved to //p' "$log")
[ "${place%,*}" -ge 1280 ] || fail "it is not on the other screen: $place"
kill -USR2 "$compositor"
wait_for 'grep -q "^window far brought back to 48,48" "$log"'
"$client" pointer 148,60 down 300,300 up
wait_for 'grep -q "^window far moved to 200,288" "$log"'
kill -USR1 "$compositor"
wait_for "grep -q '^window far back at $place\$' '$log'"
kill -USR2 "$compositor"
wait_for "grep -q '^window far back at 200,288\$' '$log'"
stop
rm -rf "$kept"
echo 'places: windows where they were'
