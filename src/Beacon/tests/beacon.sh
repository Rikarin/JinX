#!/usr/bin/env bash
# The service with its real programs, the settings and a bus: files are found by name
# and by what is in them, soon after they are saved, and not where the user wants none
# found. As a user who is not root, as src/GlanceService/tests/glances.sh has it. The
# reader has to be in /usr, which is what is seen inside.
# usage: beacon.sh <jinx-beacon> <jinx-beacon-reader> <jinx-confine> <jinx-settings>
set -euo pipefail
[ "$(id -u)" != 0 ] || { echo 'beacon.sh: not as root, whom nothing here is about' >&2; exit 2; }
beacon=$(realpath "$1") JINX_BEACON_READER=$(realpath "$2") JINX_CONFINE=$(realpath "$3") settings=$(realpath "$4")
work=$(mktemp -d "$HOME/beacon.XXXXXX")
trap 'kill $(jobs -p) 2> /dev/null || true; wait; rm -rf "$work"' EXIT
fail() { echo "beacon.sh: $1" >&2; tail -n +1 "$work"/*.log >&2; exit 1; }
wait_for() {
    for _ in $(seq 200); do
        if eval "$1"; then return; fi
        sleep 0.05
    done
    fail "waited 10 s for: $1"
}
milliseconds() { echo $(($(date +%s%N) / 1000000)); }

mkdir -p "$work/run" "$work/home/Documents/private" "$work/home/Library"
export HOME=$work/home XDG_RUNTIME_DIR=$work/run JINX_CONFINE JINX_BEACON_READER DBUS_SESSION_BUS_ADDRESS=unix:path=$work/run/bus
dbus-daemon --session --nofork --address="$DBUS_SESSION_BUS_ADDRESS" > "$work/bus.log" 2>&1 &
wait_for '[ -S "$work/run/bus" ]'
# The index is where files are looked for: it must not read its own.
state=$HOME/Documents/state; mkdir "$state" "$work/settings"
STATE_DIRECTORY=$work/settings "$settings" > "$work/settings.log" 2>&1 &
wait_for '"$settings" list > /dev/null 2>&1'
serve() {
    STATE_DIRECTORY=$state "$beacon" > "$work/beacon.log" 2>&1 & served=$!
    wait_for '"$beacon" find nothing-is-called-so 2> /dev/null; [ $? = 1 ]'
}
finds() { [ "$("$beacon" find "$1" || true)" = "$2" ]; }

cd "$HOME"
echo 'an old walrus' > Documents/old.txt
echo 'a walrus that is kept to oneself' > Documents/private/diary.txt
echo 'a walrus of an application' > Library/cache.txt
serve
wait_for 'finds diary "$HOME/Documents/private/diary.txt"'
wait_for 'finds "old walrus" "$HOME/Documents/old.txt"'

from=$(milliseconds)
echo 'The pelican has landed.' > Documents/report.txt
wait_for 'finds report "$HOME/Documents/report.txt"'
named=$(milliseconds)
wait_for 'finds pelican "$HOME/Documents/report.txt"'
read=$(milliseconds)
echo "by name after $((named - from)) ms, by what is in it after $((read - from)) ms"

# By the program that is closed in, and what is broken stops nothing.
echo '<html><p>An <b>alba</b>tross</p><script>let cormorant</script>' > Documents/page.html
head -c 3000 /dev/urandom | { printf 'PK\003\004'; cat; } > Documents/broken.docx
wait_for 'finds albatross "$HOME/Documents/page.html"'
finds index '' || fail 'the index is in the index'
finds cormorant '' || fail 'what is no text of a page was found'

# What the user takes out is gone at once, also from the disk, and comes back.
wait_for 'finds oneself "$HOME/Documents/private/diary.txt"'
"$settings" write io.jinx.Search excluded-folders "$HOME/Documents/private"
wait_for 'finds oneself ""'
wait_for '! grep -raq oneself "$state"'
finds diary '' || fail 'a file was found in a folder that was taken out'
kill "$served"; wait "$served" || true
echo 'written while nobody looked' > Documents/between.txt
rm Documents/report.txt
serve
wait_for 'finds looked "$HOME/Documents/between.txt"'
finds report '' || fail 'a file was found that is gone'
finds diary '' || fail 'what was taken out came back'
"$settings" reset io.jinx.Search excluded-folders
wait_for 'finds oneself "$HOME/Documents/private/diary.txt"'
[ "$(stat -c %a "$state/index.db")" = 600 ] || fail 'others may read the index'
! compgen -G '/tmp/jinx-reading-*' > /dev/null || fail 'a folder stayed behind'
echo 'beacon.sh: passed'
