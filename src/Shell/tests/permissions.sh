#!/usr/bin/env bash
# What an application may do is asked of the user the first time, once however often it is
# asked for meanwhile, and then kept: also over a start, and until they take it back.
# And they are told where another computer has the name of this one.
# usage: permissions.sh <compositor> <shell> <folder of pictures> <jinx-settings> <compositor's test client>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here" --lock-cgroup "$here")
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/../../Compositor/tests/common.sh"
settings=$4 client=$5 tests=$(realpath "$(dirname "$0")")
says() { wait_for "grep -q '$1' '$work/said-shell'"; }
# <pattern> <times>
times() { wait_for "[ \"\$(grep -c '$1' '$work/said-shell')\" = $2 ]"; }
ask() { gdbus call --session --timeout 60 -d io.jinx.Permissions -o /io/jinx/Permissions -m io.jinx.Permissions.Allows "$1" "${2:-network.local}"; }

export HOME=$work/home XDG_CONFIG_HOME=$work/home/.config
mkdir -p "$HOME/Desktop" "$work/state" "$work/applications/Scores.app/Contents"
contents=$work/applications/Scores.app/Contents
printf '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 8 8"><rect width="8" height="8" fill="#ff00ff"/></svg>' > "$contents/icon.svg"
printf '{"schema":"jinx.bundle/1","identifier":"org.example.Scores","name":"Scores","version":"1","entryPoint":"Contents/icon.svg","icon":"Contents/icon.svg"}' > "$contents/Info.json"
export DBUS_SESSION_BUS_ADDRESS=unix:path=$XDG_RUNTIME_DIR/bus
dbus-daemon --session --nofork --nopidfile --address="$DBUS_SESSION_BUS_ADDRESS" > "$work/said-bus" 2>&1 &
# One that lets everyone take the names of the system's services.
dbus-daemon --session --nofork --nopidfile --address="unix:path=$work/system" > "$work/said-system" 2>&1 &
export DBUS_SYSTEM_BUS_ADDRESS=unix:path=$work/system
wait_for '[ -S "$XDG_RUNTIME_DIR/bus" ] && [ -S "$work/system" ]'
"$settings" > "$work/said-settings" 2>&1 &
wait_for 'grep -q "the desktop is" "$work/said-settings"'
if [ "${LOOK:-dark}" = light ]; then gdbus call --session -d io.jinx.Settings -o /io/jinx/Settings -m io.jinx.Settings.Write io.jinx.Desktop '{"appearance": <"light">}' > /dev/null; fi
run() {
    STATE_DIRECTORY=$work/state "$shell_program" --pictures "$pictures" --wallpaper harbor --time 12:00 \
        --applications "$work/applications" --socket "$work/open" >> "$work/said-shell" 2>&1 & shell=$!
    wait_for 'gdbus wait --session --timeout 5 io.jinx.Permissions'
}
shell_program=$2 pictures=$3
run
says '^wallpaper harbor'
says '^bar on'
wait_for 'shot bare; [ "$(pixel bare 640 585)" != 000000 ]'

# Twice at once is one question, by the name of the application.
ask org.example.Scores > "$work/said-first" 2>&1 & first=$!
says '^whether “Scores” may use network.local is asked'
ask org.example.Scores > "$work/said-second" 2>&1 & second=$!
wait_for 'shot now; [ "$(pixel now 20 400)" != "$(pixel bare 20 400)" ]'
cp "$work/now.ppm" "${PICTURE:-$work/permission}-permission.ppm"
# Allow is below the other.
"$client" pointer "${ALLOW:-640,460}" down up
says '^“Scores” may use network.local'
wait "$first"; wait "$second"
[ "$(cat "$work/said-first" "$work/said-second")" = $'(true,)\n(true,)' ] || fail "a yes was answered with: $(cat "$work/said-first" "$work/said-second")"

# A hasty Return is a no, and that is kept as well.
ask org.example.Other > "$work/said-third" 2>&1 & third=$!
says '^whether “org.example.Other” may use network.local is asked'
wait_for 'shot now; [ "$(pixel now 20 400)" != "$(pixel bare 20 400)" ]'
wtype -k Escape
wait "$third"
[ "$(cat "$work/said-third")" = '(false,)' ] || fail "a no was answered with: $(cat "$work/said-third")"

# Nobody is asked again, by another shell either.
kill "$shell"; wait "$shell" 2> /dev/null || true
run
[ "$(ask org.example.Scores)$(ask org.example.Other)" = '(true,)(false,)' ] || fail 'what was said is not kept'
times 'is asked$' 2

# Taken back in the settings it is a no from then on.
gdbus call --session -d io.jinx.Settings -o /io/jinx/Settings -m io.jinx.Settings.Write io.jinx.Permissions \
    '{"allowed": <@as []>, "refused": <["org.example.Scores network.local"]>}' > /dev/null
[ "$(ask org.example.Scores)" = '(false,)' ] || fail 'what was taken back is allowed'

# What nobody knows of is not asked.
if ask org.example.Scores system.input > "$work/said-unknown" 2>&1; then fail 'there is an answer for what is no such permission'; fi
if ask '' > "$work/said-unknown" 2>&1; then fail 'nobody is allowed something'; fi
times 'is asked$' 2

# Another computer has this one's name.
DBUS_SESSION_BUS_ADDRESS=$DBUS_SYSTEM_BUS_ADDRESS python3 "$tests/computer.py" "Ada’s Computer" adas-computer-2.local > "$work/said-computer" 2>&1 &
says "^another computer has this one.s name"
says '^notification [0-9]* of io.jinx.SystemSettings'
stop
echo 'permissions: asked once, and kept'
