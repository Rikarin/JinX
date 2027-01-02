#!/usr/bin/env bash
# An application prints by the portal: it learns the paper that the user chose, and not
# the printer or the place of the file; what it hands over goes where the user said. The
# window and the service that prints are played by a few lines here (src/PrintPanel and
# src/Printing have their own tests).
# usage: print.sh <jinx-settings>
set -euo pipefail
program=$(realpath "$1") here=$(dirname "$(realpath "$0")")
work=$(mktemp -d)
trap 'kill $(jobs -p) 2> /dev/null || true; wait; rm -rf "$work"' EXIT
fail() { echo "print.sh: $1" >&2; tail -n +1 "$work"/said-* >&2; exit 1; }
wait_for() {
    for _ in $(seq 200); do
        if eval "$1"; then return; fi
        sleep 0.05
    done
    fail "waited 10 s for: $1"
}

export XDG_RUNTIME_DIR=$work DBUS_SESSION_BUS_ADDRESS=unix:path=$work/bus JINX_PRINT=$work/print
dbus-daemon --session --nofork --nopidfile --address="$DBUS_SESSION_BUS_ADDRESS" 2> "$work/said-bus" &
wait_for '[ -S "$work/bus" ]'
"$program" > "$work/said-portal" 2>&1 &
wait_for 'grep -q "the desktop is" "$work/said-portal"'
"$here/printing.py" > "$work/said-printing" 2>&1 &
wait_for 'grep -q ready "$work/said-printing"'
print() { "$here/print.py" "$@"; }
last() { tail -n 1 "$work/said-printing"; }

[[ "$(print Notes "$here/print.py")" == 'prepared 2' ]] || fail 'with no window it did not end'

# A window that answers with `answer`, and says what it was asked.
cat > "$work/window.py" <<'WINDOW'
import socket, sys
work = sys.argv[1]
server = socket.socket(socket.AF_UNIX); server.bind(work + '/print'); server.listen()
while True:
    asked = server.accept()[0]
    with open(work + '/asked', 'wb') as f: f.write(asked.makefile('rb').readline())
    asked.sendall(open(work + '/answer', 'rb').read()); asked.close()
WINDOW
python3 "$work/window.py" "$work" 2> "$work/said-window" &
wait_for '[ -S "$work/print" ]'

paper='"paper": "iso_a4_210x297mm", "size": ["21000", "29700", "423"]'
printer='{"printer": "Office", "address": "ipps://office.local/ipp/print", "copies": "2", "pages": "1-3", "two-sided": true, "short-edge": false, "color": false}'
printf pages > "$work/pages.pdf"
echo "{$paper, \"landscape\": true, \"print\": $printer}" > "$work/answer"
said=$(print Notes "$work/pages.pdf")
[[ "$said" == $'prepared 0 210.0 297.0 4.23 landscape\nprinted 0 by 1' ]] || fail "$said"
grep -q '"title":"Notes","laid-out":false' "$work/asked" || fail "asked: $(cat "$work/asked")"
[[ "$(last)" == "Print 'pages' ['Office', 'ipps://office.local/ipp/print', 'Notes', 2, '1-3', 1, 0, 0, 0, 'iso_a4_210x297mm']" ]] || fail "$(last)"

# A yes is for once, and for who got it: whoever comes with another's is asked.
rm "$work/asked"
said=$(print Notes "$work/pages.pdf" 1 7 -)
[[ "$said" == $'printed 0 by 1\nprinted 0 by 7\nprinted 0 by -' ]] || fail "$said"
grep -q '"laid-out":true' "$work/asked" || fail 'it was printed without a question'
# The pages were not made for that paper.
[[ "$(last)" == *"0, 1, 'iso_a4_210x297mm']" ]] || fail "$(last)"

# A file, whose place the application is not told.
echo "{$paper, \"save\": \"/home/ada/Notes.pdf\"}" > "$work/answer"
said=$(print Notes "$work/pages.pdf")
[[ "$said" == $'prepared 0 210.0 297.0 4.23 portrait\nprinted 0 by '* && "$said" != *ada* ]] || fail "$said"
[ "$(last)" = "Save 'pages' /home/ada/Notes.pdf" ] || fail "$(last)"

# What does not become anything, and what the user closes.
printf refused > "$work/refused.pdf"
[[ "$(print Notes "$work/refused.pdf")" == *$'\nprinted 2 by '* ]] || fail 'it is told that nothing is printed'
echo '{"paper": "x", "size": ["1", "1", "0"]}' > "$work/answer"
[ "$(print Notes "$work/pages.pdf")" = 'prepared 1' ] || fail 'closed by the user'
echo gibberish > "$work/answer"
[ "$(print Notes "$work/pages.pdf")" = 'prepared 2' ] || fail 'gibberish is an answer'
echo 'print: asked once for each, and the application knows only the paper'
