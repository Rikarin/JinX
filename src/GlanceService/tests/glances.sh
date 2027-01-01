#!/usr/bin/env bash
# The service with its real programs, closed in by the real jinx-confine: files are
# looked at, and a program that a file took over reaches nothing. As a user who is
# not root, on a kernel that lets them make namespaces, as src/Sandbox/tests has it.
# The maker, and hostile.py from here, have to be in /usr, which is what is seen
# inside.
# usage: glances.sh <jinx-glances> <jinx-glance-maker> <jinx-confine> <hostile.py>
set -euo pipefail
[ "$(id -u)" != 0 ] || { echo 'glances.sh: not as root, whom nothing here is about' >&2; exit 2; }
service=$(realpath "$1") maker=$(realpath "$2") JINX_CONFINE=$(realpath "$3") hostile=$(realpath "$4")
work=$(mktemp -d "$HOME/glances.XXXXXX")
trap 'kill $(jobs -p) 2> /dev/null || true; wait; rm -rf "$work"' EXIT
fail() { echo "glances.sh: $1" >&2; tail -n +1 "$work"/*.log >&2; exit 1; }
wait_for() {
    for _ in $(seq 200); do
        if eval "$1"; then return; fi
        sleep 0.05
    done
    fail "waited 10 s for: $1"
}

mkdir "$work/run"
export HOME=$work XDG_RUNTIME_DIR=$work/run JINX_CONFINE DBUS_SESSION_BUS_ADDRESS=unix:path=$work/run/bus
export CACHE_DIRECTORY=$work/kept
dbus-daemon --session --nofork --address="$DBUS_SESSION_BUS_ADDRESS" > "$work/bus.log" 2>&1 &
python3 - "$work" > "$work/sockets.log" 2>&1 <<'PYTHON' &
import socket, sys, time
window = socket.socket(socket.AF_UNIX); window.bind(sys.argv[1] + '/run/wayland-0'); window.listen()
net = socket.create_server(('127.0.0.1', 0))
open(sys.argv[1] + '/port.new', 'w').write(str(net.getsockname()[1]))
import os; os.rename(sys.argv[1] + '/port.new', sys.argv[1] + '/port')
time.sleep(120)
PYTHON
wait_for '[ -S "$work/run/bus" ] && [ -f "$work/port" ]'
serve() {
    JINX_GLANCE_MAKER=$1 "$service" > "$work/service-$2.log" 2>&1 & served=$!
    wait_for 'gdbus call --session -d org.freedesktop.DBus -o /org/freedesktop/DBus -m org.freedesktop.DBus.NameHasOwner io.jinx.Glances | grep -c true > /dev/null'
}
look() { gdbus call --session -d io.jinx.Glances -o /io/jinx/Glances -m io.jinx.Glances.Look "$1" "${2:-false}" | sed "s/^('\(.*\)',)\$/\1/"; }

echo secret > "$work/secret"
printf inside > "$work/hostile-$(cat "$work/port")"
serve "$hostile" hostile
kept=$(look "$work/hostile-$(cat "$work/port")")
[ -n "$kept" ] || fail 'a program had no answer'
[ "$(tail -n 1 "$kept")" = 'inside: nothing' ] || fail "it reached $(tail -n 1 "$kept")"
printf crash > "$work/crash-1"
[ -z "$(look "$work/crash-1")" ] || fail 'one that crashed had an answer'
[ -n "$(look "$work/hostile-$(cat "$work/port")" true)" ] || fail 'the service went with a crash'
! compgen -G '/tmp/jinx-reading-*' > /dev/null || fail 'a folder stayed behind'
kill "$served"; wait "$served" || true

serve "$maker" own
python3 - "$work" <<'PYTHON'
import struct, sys, zipfile, zlib
work = sys.argv[1]
def chunk(kind, data): return struct.pack('>I', len(data)) + kind + data + struct.pack('>I', zlib.crc32(kind + data))
def png(wide, high):
    row = b'\0' + bytes(x * 7 % 256 for x in range(wide * 3))
    return b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', wide, high, 8, 2, 0, 0, 0)) + chunk(b'IDAT', zlib.compress(row * high, 1)) + chunk(b'IEND', b'')
open(work + '/photo.png', 'wb').write(png(4000, 3000))
open(work + '/small.png', 'wb').write(png(640, 480))
open(work + '/broken.png', 'wb').write(png(640, 480)[:300])
open(work + '/notes.md', 'w').write('# Notes\n' * 2000)
with zipfile.ZipFile(work + '/all.zip', 'w') as made: [made.writestr(f'folder/{n}.txt', 'x' * n) for n in range(200)]
PYTHON
for name in small.png notes.md all.zip photo.png; do
    from=$(date +%s%N); kept=$(look "$work/$name"); to=$(date +%s%N)
    [ -n "$kept" ] || fail "nothing of $name"
    echo "$name: $(((to - from) / 1000000)) ms, $(head -n 1 "$kept" | cut -c1-160)"
done
from=$(date +%s%N); look "$work/photo.png" > /dev/null; to=$(date +%s%N)
echo "photo.png again: $(((to - from) / 1000000)) ms"
[ -z "$(look "$work/broken.png")" ] || fail 'something of a broken picture'
echo 'glances.sh: passed'
