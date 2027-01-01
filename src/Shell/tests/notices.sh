#!/usr/bin/env bash
# Notifications of a program on the bus: in the corner as they come, behind the clock
# after that, and still there when the shell was started again.
# usage: notices.sh <compositor> <shell> <folder of pictures> <jinx-settings> <compositor's test client>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here")
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/../../Compositor/tests/common.sh"
settings=$4 client=$5
says() { wait_for "grep -q '$2' '$work/said-$1'"; }
# <id or title>: how often that is in what is kept.
kept() { grep -o "$1" "$list" 2> /dev/null | wc -l; }

export HOME=$work/home
list=$HOME/.local/state/jinx/notifications/history.json
mkdir -p "$HOME" "$work/state" "$work/applications/Mail.app/Contents"
contents=$work/applications/Mail.app/Contents
printf '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 8 8"><rect width="8" height="8" fill="#ff00ff"/></svg>' > "$contents/icon.svg"
printf '{"schema":"jinx.bundle/1","identifier":"org.example.Mail","name":"Mail","version":"1","entryPoint":"Contents/icon.svg","icon":"Contents/icon.svg"}' > "$contents/Info.json"

unset DBUS_SESSION_BUS_ADDRESS
dbus-daemon --session --nofork --nopidfile --address="unix:path=$XDG_RUNTIME_DIR/bus" > "$work/said-bus" 2>&1 &
wait_for '[ -S "$XDG_RUNTIME_DIR/bus" ]'
"$settings" > "$work/said-settings" 2>&1 &
wait_for '"$settings" write io.jinx.Notifications do-not-disturb false > "$work/said-first" 2>&1'
shell() {
    STATE_DIRECTORY=$work/state "$jinx_shell" --pictures "$pictures" --wallpaper harbor --time 12:00 \
        --applications "$work/applications" --socket "$work/open" > "$work/said-shell" 2>&1 &
    shell=$!
    says shell '^notifications are answered for'
    says shell '^bar on'
}
jinx_shell=$2 pictures=$3
shell

# <title> <application>: one that is there for 3 seconds.
notify() {
    gdbus call --session -d org.freedesktop.Notifications -o /org/freedesktop/Notifications -m org.freedesktop.Notifications.Notify \
        test 0 '' "$1" Body '["default", "Open"]' "{\"desktop-entry\": <\"$2\">}" 3000 > "$work/said-sent" 2>&1
}
# The icon of an application is at the left of its card.
icon() { shot now; for x in $(seq 920 4 970); do [ "$(pixel now "$x" "$1")" != ff00ff ] || return 0; done; return 1; }
gone() { ! icon "$1"; }

# Nobody has allowed it yet: that is asked, and what it sent waits.
notify First org.example.Mail
says shell '^whether org.example.Mail may notify is asked'
wait_for 'icon 72'
[ "$(kept First)" = 0 ] || fail 'it is kept before it was allowed'
# Allow is the last of the two buttons.
"$client" pointer 1230,122 down up 640,500
says shell '^notification 1 of org.example.Mail'
wait_for '[ "$(kept First)" = 1 ]'
wait_for '"$settings" read io.jinx.Notifications allowed 2>&1 | grep -q org.example.Mail'
# It comes, and goes by itself.
wait_for 'icon 72'
wait_for 'gone 72'

# Behind the clock it still is, and a press beside closes that.
"$client" pointer 1210,14 down up 640,500
says shell '^notification center on HEADLESS-1'
wait_for 'icon 105'
"$client" pointer 300,400 down up
says shell '^notification center closed'
wait_for 'gone 105'

# Nothing is to disturb: it is kept and not shown.
"$settings" write io.jinx.Notifications do-not-disturb true
# Both are heard of on one bus, in their order.
wait_for 'notify Second org.example.Mail && [ "$(kept Second)" != 0 ]'
before=$(grep -c '^notification [0-9]' "$work/said-shell")
notify Third org.example.Mail
wait_for '[ "$(kept Third)" = 1 ]'
[ "$(grep -c '^notification [0-9]' "$work/said-shell")" = "$before" ] || fail 'it disturbs'

# Whom the user refused is told so.
"$settings" reset io.jinx.Notifications allowed
"$settings" write io.jinx.Notifications refused org.example.Mail
wait_for '! notify Fourth org.example.Mail'
grep -q AccessDenied "$work/said-sent" || fail 'it is not told that it may not'

# All of it is there when the shell is started again.
kill "$shell"
wait "$shell" 2> /dev/null || true
shell
"$client" pointer 1210,14 down up 640,500
says shell '^notification center on HEADLESS-1'
wait_for 'icon 105'
stop
echo 'notices: asked about, shown, kept, silent when it is to be, and there after a restart'
