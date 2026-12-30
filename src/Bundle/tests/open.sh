#!/usr/bin/env bash
# `open` with a socket as systemd's: what is asked for starts, with its files, and
# nothing does that is not an application, not signed, not whole, not wanted or
# not trusted any more.
# usage: open.sh <folder of open> <folder of jinx-bundle>
#   (in a container: it takes /run/jinx, /usr/share/jinx/pki, /var/lib/jinx-pki and
#   /usr/lib/jinx/applications)
set -euo pipefail
open=$(realpath "$1")/open tool=$(realpath "$2")/jinx-bundle work=$(mktemp -d) server=
pki=/usr/share/jinx/pki machine=/var/lib/jinx-pki system=/usr/lib/jinx/applications
for each in /run/jinx/open "$pki" "$machine" "$system"; do
    [ ! -e "$each" ] || { echo "open: $each is there already, and would be lost" >&2; exit 1; }
done
trap '[ -z "$server" ] || kill "$server"; rm -rf "$work" /run/jinx/open "$pki" "$machine" "$system"' EXIT
fail() { echo "open: $*" >&2; exit 1; }
# <what is expected in ran, a line each>
ran() {
    for _ in $(seq 100); do
        [ "$(sort "$work/ran" 2> /dev/null)" != "$(printf '%s\n' "$@" | sort)" ] || return 0
        sleep 0.1
    done
    fail "ran: $(cat "$work/ran")"
}
# <what it says> <arguments of open>
refuses() {
    local what="$1"; shift
    ! "$open" "$@" 2> "$work/said" || fail "it opened $*"
    grep -q "$what" "$work/said" || fail "$*: $(cat "$work/said")"
}

cd "$work"
export HOME=$work/home
unset XDG_DATA_HOME JINX_IDENTITY
mkdir -p notes home/Applications elsewhere /run/jinx "$pki/roots" "$system"
# shellcheck disable=SC2016
printf '#!/bin/sh\necho "${JINX_BUNDLE##*/} $*" >> %s/ran\n' "$work" > program
chmod +x program
echo '<svg xmlns="http://www.w3.org/2000/svg"/>' > notes/icon.svg
# <name> <more of its Info.json> <folder> <identity>
make() {
    cat > notes/Info.json <<INFO
{"schema": "jinx.bundle/1", "identifier": "io.jinx.$1", "name": "$1", "version": "1.0",
 "entryPoint": "Contents/Bin/it", "icon": "Contents/Resources/icon.svg"$2}
INFO
    "$tool" pack notes --program program --output "$3" --identity "$4" > /dev/null
}
"$tool" identity ours --name Ours > /dev/null
"$tool" identity ada --name Ada > /dev/null
"$tool" identity eve --name Eve > /dev/null
cp ours/root.pem "$pki/roots/ours.pem"
text='"documentTypes": [{"name": "Text", "extensions": ["txt"]}]'
make Notes ", $text" home/Applications ours
make Notes ", $text" elsewhere ours
make Folders ', "opensFolders": true, "urlSchemes": ["https"]' "$system" ours

# In the place of the window: says what it was asked, and answers.
cat > dialog <<'DIALOG'
#!/bin/sh
cat >> "$WORK/asked"
[ ! -e "$WORK/agrees" ] || echo yes
DIALOG
chmod +x dialog
export WORK=$work JINX_OPEN_DIALOG=$work/dialog

refuses 'was not opened' -a notes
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
' "$open" > listens 2> journal &
server=$!
until grep -q listening listens; do sleep 0.1; done

# The first start of what did not come with the system asks, until there is a yes.
refuses 'you did not agree' -a notes
grep -q '"first".*"Notes".*"Ours"' asked || fail "it asked $(cat asked)"
touch agrees
"$open" -a notes
rm agrees asked
touch 'a b.txt' other.bin
"$open" home/Applications/Notes.app
"$open" "$work/home/../home/Applications/Notes.app/" other.bin --option
"$open" -a io.jinx.Notes
"$open" 'a b.txt'
"$open" "file://$work/a%20b.txt"
# The system's own does not.
"$open" "$work/elsewhere"
"$open" https://example.org/a
# One that does not wait for the answer, as the shell.
unheard() {
    python3 -c '
import json, socket, sys
one = socket.socket(socket.AF_UNIX)
one.connect("/run/jinx/open")
one.sendall((json.dumps({"bundle": sys.argv[1], "arguments": ["gone"], "isHeard": False}) + "\n").encode())
one.close()
' "$1"
}
unheard "$work/home/Applications/Notes.app"
all=('Notes.app ' 'Notes.app ' "Notes.app $work/other.bin --option" 'Notes.app ' "Notes.app $work/a b.txt" "Notes.app $work/a b.txt"
    "Folders.app $work/elsewhere" 'Folders.app https://example.org/a' 'Notes.app gone')
ran "${all[@]}"
[ ! -e asked ] || fail "it asked again: $(cat asked)"

refuses 'no application opens files' other.bin
refuses 'not there' none.txt
refuses 'no application opens gopher links' gopher://example.org
refuses 'no application of that name' -a Nobody
refuses 'not one of the applications' elsewhere/Notes.app
# Where one of several cannot be opened none is.
refuses 'not there' 'a b.txt' none.txt

# Somebody else's in its place: not trusted, and once trusted asked about again.
make Notes ", $text" home/Applications ada
refuses 'does not trust' -a notes
grep -q "$machine/roots" said || fail "it does not say what can be done: $(cat said)"
install -D -m 644 ada/root.pem "$machine/roots/ada.pem"
refuses 'you did not agree' -a notes
grep -q '"Ada"' asked || fail "it asked $(cat asked)"
touch agrees
"$open" -a notes
all+=('Notes.app ')
ran "${all[@]}"

# Trusted, agreed to, and changed: by a byte, by a file, and by its Info.json.
cp -R home/Applications/Notes.app whole
restore() { rm -rf home/Applications/Notes.app; cp -R whole home/Applications/Notes.app; }
printf 'echo more\n' >> home/Applications/Notes.app/Contents/Bin/it
refuses 'were signed' -a notes
grep -q 'get it again' said || fail "it does not say what can be done: $(cat said)"
restore
echo x > home/Applications/Notes.app/Contents/Resources/more
refuses 'does not have the files' -a notes
restore
sed -i 's/"1.0"/"1.1"/' home/Applications/Notes.app/Contents/Info.json
refuses 'the signature is of' -a notes
echo '{}' > home/Applications/Notes.app/Contents/Info.json
refuses 'it has no identifier' home/Applications/Notes.app
restore
rm -r home/Applications/Notes.app/Contents/_Signature
refuses 'it is not signed' -a notes
# On the desktop there is a window for it.
rm -f asked
unheard "$work/home/Applications/Notes.app"
for _ in $(seq 100); do [ ! -s asked ] || break; sleep 0.1; done
grep -q '"refused".*"Notes".*it is not signed' asked || fail "nobody was told: $(cat asked)"

# One that trusts itself, with its own root beside it, is still nobody.
make Notes ", $text" home/Applications eve
cat eve/root.pem >> home/Applications/Notes.app/Contents/_Signature/certificates.pem
refuses 'does not trust' -a notes
# Nor does one pass for the system's.
make Folders ', "opensFolders": true' home/Applications ours
refuses 'not one of the applications' home/Applications/Folders.app

# What was trusted and is revoked.
restore
"$open" -a notes
all+=('Notes.app ')
ran "${all[@]}"
mkdir -p "$machine/revoked"
"$tool" revoke whole/Contents/_Signature/certificates.pem --identity ada --output "$machine/revoked/ada.pem" > /dev/null
refuses 'was revoked' -a notes
grep -q 'Do not use it' said || fail "it does not say what can be done: $(cat said)"
ran "${all[@]}"

# One that quits by an error of its own: a window says so, with the last it wrote,
# and it starts again if that is wanted. One that ends otherwise has none.
# <how it ends>
ends() {
    printf '#!/bin/sh\necho "${JINX_BUNDLE##*/} $*" >> %s/ran\necho "the last words" >&2\n%s\n' "$work" "$1" > program
    make Notes ", $text" home/Applications ours
}
touch agrees
# shellcheck disable=SC2016
ends '[ ! -e "$WORK/once" ] || rm "$WORK/agrees"; touch "$WORK/once"; kill -SEGV $$'
rm -f asked
"$open" -a notes
all+=('Notes.app ' 'Notes.app ')
ran "${all[@]}"
for _ in $(seq 100); do [ "$(grep -c crashed asked)" -lt 2 ] || break; sleep 0.1; done
[ "$(grep -c '"crashed".*"Notes".*SEGV.*the last words' asked)" = 2 ] || fail "it was told: $(cat asked)"
grep -q 'the last words' journal || fail 'what it wrote is not in the journal'
# shellcheck disable=SC2016
for how in 'exit 3' 'kill -TERM $$' 'kill -KILL $$'; do
    ends "$how"
    touch agrees
    rm -f asked
    "$open" -a notes
    all+=('Notes.app ')
    ran "${all[@]}"
done
# The one after it has nothing to wait for but the ones before.
until ! pgrep -f "$open --serve" > /dev/null; do sleep 0.1; done
! grep -q crashed asked 2> /dev/null || fail "it did not crash: $(cat asked)"

# Without a root there is no telling, and nothing starts.
rm "$pki/roots/ours.pem"
refuses 'no roots' "$system/Folders.app"
ran "${all[@]}"
echo 'open: what is signed, whole, trusted and wanted, and nothing else'
