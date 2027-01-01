#!/usr/bin/env bash
# Command-Space opens the search window over all else, where keys alone find a page of
# the settings and an application, and open it; a sum goes to the clipboard.
# usage: search.sh <compositor> <shell> <folder of pictures> <compositor's test client>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here")
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/../../Compositor/tests/common.sh"
client=$4
says() { wait_for "[ \"\$(grep -c '^$1' '$work/said-shell')\" = $2 ]"; }
differs() { shot now; [ "$(pixel now "$1" "$2")" != "$(pixel bare "$1" "$2")" ]; }
same() { shot now; [ "$(pixel now "$1" "$2")" = "$(pixel bare "$1" "$2")" ]; }
# As approval.sh has them.
press() {
    local before=() count
    for ((count = 1; count < $1; count++)); do before+=(-p "F$count"); done
    wtype "${before[@]}" "${@:3}" -k "$2"
}
type() { wtype -p x "$1"; }
ask() { wtype -M logo -k space -m logo; }

mkdir -p "$work/applications/Settings.app/Contents"
cat > "$work/applications/Settings.app/Contents/Info.json" <<'INFO'
{"schema": "jinx.bundle/1", "identifier": "io.jinx.SystemSettings", "name": "System Settings", "version": "1", "entryPoint": "Contents/Info.json"}
INFO
# What systemd does: hears what is to be opened.
python3 -c '
import json, os, socket, sys
end = socket.socket(socket.AF_UNIX)
end.bind(sys.argv[1])
end.listen()
while True:
    one = end.accept()[0]
    asked = json.loads(one.makefile().readline())
    print("open", os.path.basename(asked["bundle"]), *asked["arguments"], flush=True)
' "$work/open" > "$work/said-open" 2>&1 &
wait_for '[ -S "$work/open" ]'
# There is no index here, which a sum and the settings do without.
DBUS_SESSION_BUS_ADDRESS=unix:path=$work/none "$2" --applications "$work/applications" --socket "$work/open" --pictures "$3" --wallpaper harbor --time 12:00 > "$work/said-shell" 2>&1 &
says 'wallpaper harbor' 1
wtype -s 60000 &
foot --app-id=under --title=Under --window-size-pixels=400x300 sh -c 'cat > "$0"' "$work/heard" 2> "$work/said-under" &
says 'menus of under' 1
wait_for 'shot bare; [ "$(pixel bare 640 4)" != "$desktop" ]'

# The same keys close it, and so do Escape and a press beside it.
for way in keys escape press; do
    closed=$(grep -c '^search closed' "$work/said-shell" || true)
    ask
    wait_for 'differs 640 150'
    case $way in
        keys) ask ;;
        escape) press 1 Escape ;;
        press) "$client" pointer 1200,600 down up ;;
    esac
    says 'search closed' $((closed + 1))
    wait_for 'same 640 150'
done

ask
wait_for 'differs 640 150'
type dark
wait_for 'differs 640 230'
cp "$work/now.ppm" "${PICTURE:-$work/search}.ppm"
press 28 Return
says 'search closed' 4
wait_for "grep -qx 'open Settings.app --pane=appearance' '$work/said-open'"

ask
wait_for 'differs 640 150'
type '2+3'
wait_for 'differs 640 230'
press 28 Return
says 'search closed' 5
wait_for "grep -q '^search: .*5$' '$work/said-shell'"

# The window below heard nothing of it, and has the keyboard again.
type after
press 28 Return
wait_for '[ -s "$work/heard" ]'
[ "$(cat "$work/heard")" = after ] || fail "a window heard $(cat "$work/heard")"
stop
echo 'search: keys alone find and open'
