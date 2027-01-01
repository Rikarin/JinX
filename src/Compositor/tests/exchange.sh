#!/usr/bin/env bash
# What is copied in a GTK application is pasted in another and in one that is not
# GTK's, and the other way round: a text, HTML, a picture and a file, while who copied
# is there and after.
# usage: exchange.sh <program> <client>
set -euo pipefail
export GDK_BACKEND=wayland GSK_RENDERER=cairo GTK_A11Y=none GSETTINGS_BACKEND=memory
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/common.sh"
client=$2 copier=$(dirname "$0")/gtk-copier.py
point() { "$client" pointer "$@" || fail "pointer $*"; }
says() { wait_for "grep -q '$2' '$work/said-$1'"; }
same() { wait_for "cmp -s '$work/$1' '$work/$2'"; }
# <name> <command...>: a window of that name, pressed on.
pressed() {
    local name=$1 at
    shift
    "$@" > "$work/said-$name" 2>&1 & opened=$!
    wait_for "grep -q '^window $name [0-9]*x[0-9]* at' '$log'"
    at=$(sed -n "s/^window $name [0-9]*x[0-9]* at //p" "$log" | tail -n 1)
    point $((at + 50)),$((at + 50)) down up
    says "$name" '^copied'
}
# <name> <command...>: one that pastes, into a folder of that name.
pastes() {
    local name=$1
    shift
    mkdir "$work/$name"
    "$@" > "$work/said-$name" 2>&1 & paster=$!
}
ends() { kill -KILL "$1"; wait "$1" 2> /dev/null || true; }

printf 'a pelican, and a na\xc3\xafve one' > "$work/text"
printf '<b>a pelican</b>' > "$work/html"
printf '%s' "$work/a file.txt" > "$work/files"
touch "$work/a file.txt"
# Four pixels: red, green, blue and white.
python3 - "$work/picture" <<'PYTHON'
import struct, sys, zlib
part = lambda kind, data: struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
rows = b"\0\xff\0\0\0\xff\0" + b"\0\0\0\xff\xff\xff\xff"
open(sys.argv[1], "wb").write(b"\x89PNG\r\n\x1a\n" + part(b"IHDR", struct.pack(">IIBBBBB", 2, 2, 8, 2, 0, 0, 0))
    + part(b"IDAT", zlib.compress(rows)) + part(b"IEND", b""))
PYTHON
pixels() { python3 -c '
import gi, sys
gi.require_version("Gdk", "4.0")
from gi.repository import Gdk
its = Gdk.Texture.new_from_filename(sys.argv[1])
loader = Gdk.TextureDownloader.new(its)
loader.set_format(Gdk.MemoryFormat.R8G8B8)
data, stride = loader.download_bytes()
print(its.get_width(), its.get_height(), [data.get_data()[y * stride:y * stride + 6].hex() for y in range(2)])' "$1"; }
wanted=$(pixels "$work/picture")

wtype -s 600000 & keyboard=$!
# <name of who pasted it with GTK>
whole() {
    says "$1" '^pasted'
    for each in text html files; do same "$each" "$1/$each"; done
    [ "$(pixels "$work/$1/picture")" = "$wanted" ] || fail "$1: another picture: $(pixels "$work/$1/picture")"
}

pressed theirs python3 "$copier" theirs copy "$work/text" "$work/html" "$work/picture" "$work/a file.txt"
theirs=$opened
pastes here python3 "$copier" here paste "$work/here"
whole here
ends "$paster"
pastes ours "$client" pastes ours "$work/ours"
same text 'ours/text_plain;charset=utf-8'
same html ours/text_html
wait_for "grep -q 'a%20file.txt' '$work/ours/text_uri-list'"
[ "$(pixels "$work/ours/image_png")" = "$wanted" ] || fail 'another picture'
ends "$paster"
wait_for "grep -q '^copied: [0-9]* kinds kept' '$log'"
ends "$theirs"
wait_for "grep -q '^copied: its application is gone' '$log'"
pastes later python3 "$copier" later paste "$work/later"
whole later
ends "$paster"

printf 'file://%s/a%%20file.txt\r\n' "$work" > "$work/list"
pressed mine "$client" copies mine "text/plain;charset=utf-8=$work/text" "text/html=$work/html" "image/png=$work/picture" "text/uri-list=$work/list"
mine=$opened
pastes there python3 "$copier" there paste "$work/there"
whole there
ends "$paster"; ends "$mine"; ends "$keyboard"
echo 'exchange: text, HTML, pictures and files, with GTK, both ways'
stop
