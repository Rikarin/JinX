#!/usr/bin/env bash
# `jinx-bundle pack` and `open` with a socket as systemd's: what is asked for
# starts, with its files, and nothing that is not an application does.
# usage: open.sh <folder of open and jinx-bundle>    (in a container: it takes /run/jinx/open)
set -euo pipefail
programs=$(realpath "$1") work=$(mktemp -d) server=
trap '[ -z "$server" ] || kill "$server"; rm -rf "$work" /run/jinx/open' EXIT
fail() { echo "open: $*" >&2; exit 1; }
# <what is expected in ran, a line each>
ran() {
    for _ in $(seq 100); do
        [ "$(sort "$work/ran" 2> /dev/null)" != "$(printf '%s\n' "$@" | sort)" ] || return 0
        sleep 0.1
    done
    fail "ran: $(cat "$work/ran")"
}
refuses() { ! "$programs/open" "$@" 2> "$work/said" || fail "it opened $*"; }

cd "$work"
export HOME=$work/home
mkdir -p home/Applications elsewhere /run/jinx
# shellcheck disable=SC2016
printf '#!/bin/sh\necho "${JINX_BUNDLE##*/} $*" >> %s/ran\n' "$work" > program
chmod +x program
echo '<svg xmlns="http://www.w3.org/2000/svg"/>' > icon.svg
cat > Info.json <<'INFO'
{"schema": "jinx.bundle/1", "identifier": "io.jinx.Notes", "name": "Notes", "version": "1.0",
 "entryPoint": "Contents/Bin/notes", "icon": "Contents/Resources/icon.svg",
 "documentTypes": [{"name": "Text", "extensions": ["txt"]}]}
INFO
"$programs/jinx-bundle" pack Info.json program home/Applications icon.svg
[ "$("$programs/jinx-bundle" show home/Applications/Notes.app)" = $'Notes 1.0, io.jinx.Notes\nopens Text: txt' ] || fail 'show'
! "$programs/jinx-bundle" pack Info.json program home/Applications icon.svg 2> /dev/null || fail 'one was packed over another'
"$programs/jinx-bundle" pack Info.json program elsewhere icon.svg

refuses -a notes
grep -q 'was not opened' said || fail 'nobody listens, and that is not said'
rm -f /run/jinx/open
python3 -c '
import socket, subprocess, sys
server = socket.socket(socket.AF_UNIX)
server.bind("/run/jinx/open")
server.listen()
print("listening", flush=True)
while True:
    asked = server.accept()[0]
    subprocess.Popen([sys.argv[1], "--serve"], stdin=asked)
    asked.close()
' "$programs/open" > listens 2> journal &
server=$!
until grep -q listening listens; do sleep 0.1; done

touch 'a b.txt' other.bin
"$programs/open" home/Applications/Notes.app
"$programs/open" "$work/home/../home/Applications/Notes.app/" other.bin --option
"$programs/open" -a notes
"$programs/open" -a io.jinx.Notes
"$programs/open" 'a b.txt'
# One that does not wait for the answer, as the shell.
python3 -c '
import socket, sys
one = socket.socket(socket.AF_UNIX)
one.connect("/run/jinx/open")
one.sendall(("{\"bundle\": \"%s\", \"arguments\": [\"gone\"]}\n" % sys.argv[1]).encode())
one.close()
' "$work/home/Applications/Notes.app"
all=('Notes.app ' "Notes.app $work/other.bin --option" 'Notes.app ' 'Notes.app ' "Notes.app $work/a b.txt" 'Notes.app gone')
ran "${all[@]}"

refuses other.bin
refuses none.txt
refuses -a Nobody
refuses elsewhere/Notes.app
grep -q 'not one of the applications' said || fail "elsewhere: $(cat said)"
refuses /bin
echo '{}' > home/Applications/Notes.app/Contents/Info.json
refuses home/Applications/Notes.app
grep -q 'it has no identifier' said || fail "damaged: $(cat said)"
ran "${all[@]}"
echo 'open: by folder, name and file, and nothing else'
