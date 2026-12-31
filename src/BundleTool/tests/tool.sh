#!/usr/bin/env bash
# The commands, as they are typed: from a package to a signed application and its
# image, as text and as an editor reads it, and that nothing false is taken.
# usage: tool.sh <folder of jinx-bundle and sable-bundle>
set -euo pipefail
programs=$(realpath "$1") work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fail() { echo "tool: $*" >&2; exit 1; }
cd "$work"
export HOME=$work/home SOURCE_DATE_EPOCH=
unset XDG_DATA_HOME SABLE_MESSAGE_FORMAT JINX_IDENTITY
SOURCE_DATE_EPOCH=$(date +%s)
tool="$programs/jinx-bundle"

mkdir -p home notes/target
cat > notes/Info.json <<'INFO'
{"schema": "jinx.bundle/1", "identifier": "io.jinx.Notes", "name": "Notes", "version": "1.0",
 "entryPoint": "Contents/Bin/notes", "icon": "Contents/Resources/icon.svg",
 "documentTypes": [{"name": "Text", "extensions": ["txt"]}], "urlSchemes": ["notes"]}
INFO
echo '<svg xmlns="http://www.w3.org/2000/svg"/>' > notes/icon.svg
# In the place of Sable: says what it does, in Sable's words.
cat > sable <<'SABLE'
#!/bin/sh
echo "$PWD $*" >> "$ASKED"
[ ! -e broken ] || { echo '{"type":"diagnostic","severity":"error","message":"no","rendered":"error: no"}'; exit 1; }
printf '#!/bin/sh\necho notes\n' > target/jinx-notes
chmod +x target/jinx-notes
echo '{"type":"message","text":"Compiling notes"}'
echo "{\"type\":\"artifact\",\"kind\":\"library\",\"name\":\"notes\",\"path\":\"$PWD/target/libnotes.sablelib\"}"
echo "{\"type\":\"artifact\",\"kind\":\"executable\",\"name\":\"jinx-notes\",\"path\":\"$PWD/target/jinx-notes\"}"
SABLE
chmod +x sable
export SABLE=$work/sable ASKED=$work/asked

# One command, with an identity that is made the first time.
made=$(cd notes && "$programs/sable-bundle" --image 2> "$work/said") || fail "it made nothing: $(cat said)"
[ "$made" = $'./target/bundles/Notes.app\n./target/bundles/Notes.jdi' ] || fail "it made $made"
grep -q 'made an identity in .*/home/.local/share/jinx/signing' said || fail "the identity: $(cat said)"
grep -q "^$work/notes build --release" asked || fail "sable was asked: $(cat asked)"
app=notes/target/bundles/Notes.app
[ "$("$app/Contents/Bin/notes")" = notes ] || fail 'it does not run'
[ "$(stat -c %a home/.local/share/jinx/signing/developer.key)" = 600 ] || fail 'others can read the key'
"$tool" show "$app" > shown
printf 'Notes 1.0, io.jinx.Notes\nopens Text: txt\nopens links: notes\n' | cmp - shown || fail 'show'

# The same again, to the last byte; and as an editor reads it.
cp -R notes/target/bundles first
SABLE_MESSAGE_FORMAT=json "$tool" build notes --image > lines
diff -r first notes/target/bundles || fail 'two builds differ'
python3 - <<'PYTHON'
import json
lines = [json.loads(line) for line in open("lines")]
assert [line["type"] for line in lines] == ["message", "artifact", "artifact", "bundle", "image"], lines
assert lines[3]["identifier"] == "io.jinx.Notes" and len(lines[3]["root"]) == 64, lines[3]
PYTHON

# A system that trusts who signed it, and one that does not.
identity=home/.local/share/jinx/signing
mkdir -p ours/roots ours/revoked theirs/roots
cp "$identity/root.pem" ours/roots/
"$tool" identity other --name Eve > /dev/null
cp other/root.pem theirs/roots/
"$tool" verify --pki ours "$app" notes/target/bundles/Notes.jdi > /dev/null
refuses() {
    ! "$tool" verify --pki "$2" "$3" > /dev/null 2> said || fail "it took $1"
    grep -q "$4" said || fail "$1: $(cat said)"
}
refuses 'a stranger' theirs "$app" 'does not trust'
refuses "a stranger's image" theirs notes/target/bundles/Notes.jdi 'does not trust'
refuses 'nobody' /nowhere "$app" 'no roots'
cp -R "$app" Changed.app
echo x >> Changed.app/Contents/Bin/notes
refuses 'one that was changed' ours Changed.app 'were signed'
# What only the system's own may have is refused, but for who makes the system.
cp -R "$app" Own.app
python3 - <<'PYTHON'
import json
path = "Own.app/Contents/Info.json"
info = json.load(open(path))
info["permissions"] = ["display", "system.processes"]
json.dump(info, open(path, "w"))
PYTHON
! "$tool" sign --identity "$identity" Own.app > /dev/null 2> said || fail 'it signed for more than anybody may have'
grep -q 'asks for system.processes' said || fail "system.processes: $(cat said)"
"$tool" sign --system --identity "$identity" Own.app > /dev/null
refuses "one that takes what is the system's" ours Own.app 'asks for system.processes'
"$tool" verify --system --pki ours Own.app > /dev/null
"$tool" revoke "$app" --output ours/revoked/ours.pem > /dev/null
refuses 'one that was revoked' ours "$app" 'was revoked'
if command -v openssl > /dev/null; then
    openssl crl -in ours/revoked/ours.pem -noout -CAfile "$identity/root.pem" > said 2>&1 || true
    grep -q 'verify OK' said || fail "openssl does not take the list: $(cat said)"
fi
# A list of somebody else's is not lost.
! "$tool" revoke other/developer.pem --identity other --output ours/revoked/ours.pem 2> said || fail 'it wrote over a list'

touch notes/broken
! "$tool" build notes > /dev/null 2> said || fail 'it made what does not build'
grep -q '^error: no$' said && grep -q 'does not build' said || fail "broken: $(cat said)"
echo 'tool: from a package to a signed application and its image'
