#!/usr/bin/env bash
# Whether jinx-as-caller is whom it is asked by, and nobody else.
#
#   caller.sh <jinx-as-caller>      as root, in a container: it adds an account
set -euo pipefail

program="$(realpath "$1")"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
chmod 755 "$work"
id tester > /dev/null 2>&1 || useradd --create-home --uid 1234 tester

cat > "$work/ask.py" << 'END'
# Connects as a user and prints what the program that was started says.
import os, socket, sys, subprocess, tempfile
program, user, given, *rest = sys.argv[1:]
path = os.path.join(os.path.dirname(sys.argv[0]), "socket")
if os.path.exists(path): os.unlink(path)
server = socket.socket(socket.AF_UNIX)
server.bind(path)
os.chmod(path, 0o666)
server.listen(1)
child = os.fork()
if child == 0:
    os.setgroups([])
    os.setgid(int(user)); os.setuid(int(user))
    client = socket.socket(socket.AF_UNIX)
    client.connect(path)
    client.sendall(given.encode().decode("unicode_escape").encode())
    client.shutdown(socket.SHUT_WR)
    said = b""
    while True:
        # What was sent and not read ends it so.
        try: more = client.recv(4096)
        except ConnectionResetError: break
        if not more: break
        said += more
    sys.stdout.write(said.decode())
    sys.exit(0)
stream, _ = server.accept()
status = subprocess.run([program, *rest], stdin=stream, stdout=stream, stderr=stream, env={"PATH": "/usr/bin", "HOME": "/root"}).returncode
stream.close()
os.waitpid(child, 0)
sys.exit(status)
END
ask() { python3 "$work/ask.py" "$program" "$@" 2>&1 || true; }
fail() { echo "caller.sh: $*" >&2; exit 1; }

person="$(id -u tester)"
# shellcheck disable=SC2016
said="$(ask "$person" 'hello\n' /bin/sh -c 'read -r l; echo "$l $(id -u) $(id -ru) $(id -G) $HOME $USER $PWD $XDG_RUNTIME_DIR $WAYLAND_DISPLAY"')"
[ "$said" = "hello $person $person $(id -G tester) $(getent passwd tester | cut -d: -f6) tester $(getent passwd tester | cut -d: -f6) /run/user/$person wayland-0" ] || fail "is not them: $said"

# And never anybody else again.
said="$(ask "$person" '' /usr/bin/python3 -c '
import os
for what in (lambda: os.setuid(0), lambda: os.setgid(0), lambda: os.setgroups([0]), lambda: open("/etc/shadow").read()):
    try: what(); print("could")
    except PermissionError: print("no")')"
[ "$said" = $'no\nno\nno\nno' ] || fail "may be root again: $said"

# The system's own accounts have no desktop, root least of all.
for other in 0 1 65534; do
    said="$(ask "$other" '' /usr/bin/id -u)"
    [[ "$said" == *"user $other has no desktop"* ]] || fail "$other was let in: $said"
done

# Whom it is for is believed only where that was said in the unit.
said="$(ask "$person" '0\n' /usr/bin/id -u)"
[ "$said" = "$person" ] || fail "they said who they are: $said"
said="$(ask 0 "$person"'\nhello\n' --named /bin/sh -c 'id -u; cat')"
[ "$said" = "$person"$'\nhello' ] || fail "the system could not say who it is for: $said"
for line in '0\n' '\n' '-1\n' '4294967296\n' '4294968530\n' '1234567890123\n' "$person"; do
    said="$(ask 0 "$line" --named /usr/bin/id -u)"
    [[ "$said" == jinx-as-caller:* ]] || fail "'$line' was taken: $said"
done
[[ "$(ask 0 '54321\n' --named /usr/bin/id -u)" == *'cannot be user 54321'* ]] || fail 'someone who is not there'

echo 'caller.sh: who asks is who it is'
