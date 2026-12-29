#!/usr/bin/env bash
# The question for a password: over all else, with the keyboard, and answered
# to who asked. (The places are those of the font.)
# usage: approval.sh <compositor> <shell> <folder of pictures> <compositor's test client>
set -euo pipefail
here=$(sed -n 's/^0:://p' /proc/self/cgroup)
flags=(--shell-cgroup "$here")
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/../../Compositor/tests/common.sh"

says() { wait_for "grep -q '$2' '$work/said-$1'"; }
differs() { shot now; [ "$(pixel now "$1" "$2")" != "$(pixel bare "$1" "$2")" ]; }
same() { shot now; [ "$(pixel now "$1" "$2")" = "$(pixel bare "$1" "$2")" ]; }

"$2" --pictures "$3" --wallpaper harbor --time 12:00 --approval "$work/approval" > "$work/said-shell" 2>&1 &
says shell '^wallpaper harbor'
wtype -s 60000 &
# A window that hears no key of the password.
foot --app-id=under --title=Under --window-size-pixels=400x300 sh -c 'cat > "$0"' "$work/heard" 2> "$work/said-under" &
says shell '^menus of under'
wait_for 'shot bare; [ "$(pixel bare 640 4)" != "$desktop" ]'

# The shell goes by the keys' numbers, and wtype numbers them in the order they
# come: 1 is Escape, 15 Tab and 28 Return. So others are let go first, to have the
# right one.
# <number> <key>: presses it.
press() {
    local before=() count
    for ((count = 1; count < $1; count++)); do before+=(-p "F$count"); done
    wtype "${before[@]}" -k "$2"
}
type() { wtype -p x "$1"; }

# What jinx-approval does, with a wrong password first: says what it hears.
# <file> <own: true or false>
ask() {
    python3 -c '
import json, socket, sys
end = socket.socket(socket.AF_UNIX)
end.connect(sys.argv[1])
lines = end.makefile("rw")
def say(text):
    lines.write(text + "\n")
    lines.flush()
say(json.dumps({"application": "Files", "message": "Add Ada Lovelace (ada).", "isOwn": sys.argv[2] == "true", "people": [{"name": "jinx", "fullName": "JinX User"}]}))
while line := lines.readline().strip():
    reply = json.loads(line)
    print("heard", reply["name"], reply["password"], flush=True)
    if reply["password"] == "secret":
        sys.exit()
    say("again")
print("heard no", flush=True)
' "$work/approval" "$2" > "$work/said-$1" 2>&1 &
}

ask own true
says shell '^a question of Files: Add Ada'
wait_for 'differs 100 600 && differs 640 360'
cp "$work/now.ppm" "${PICTURE:-$work/question}.ppm"
type wrong
press 28 Return
says own '^heard jinx wrong$'
says shell '^the password was wrong'
type secret
press 28 Return
says own '^heard jinx secret$'
says shell '^the question is over'
wait_for 'same 100 600'

# Escape is a no.
ask refused true
wait_for "[ \"\$(grep -c '^a question of' '$work/said-shell')\" = 2 ]"
wait_for 'differs 100 600'
press 1 Escape
says refused '^heard no$'
wait_for 'same 100 600'

# Who is no administrator types a name as well.
ask other false
wait_for "[ \"\$(grep -c '^a question of' '$work/said-shell')\" = 3 ]"
wait_for 'differs 100 600'
type jinx
press 15 Tab
type secret
press 28 Return
says other '^heard jinx secret$'
wait_for 'same 100 600'

# The window has the keyboard again, and heard nothing of it.
type after
press 28 Return
wait_for '[ -s "$work/heard" ]'
[ "$(cat "$work/heard")" = after ] || fail "a window heard $(cat "$work/heard")"
stop
