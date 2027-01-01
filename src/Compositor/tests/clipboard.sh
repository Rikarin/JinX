#!/usr/bin/env bash
# What is copied outlives its application, whole: how it came, by all its names and
# however large, but not a password, not half of it, and not for whoever did not ask.
# usage: clipboard.sh <program> <client>
set -euo pipefail
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/common.sh"
client=$2
point() { "$client" pointer "$@" || fail "pointer $*"; }
says() { wait_for "grep -q '$2' '$work/said-$1'"; }
# <name> <kind=file...>: a window that copies these, by a press on it.
copies() {
    "$client" copies "$@" > "$work/said-$1" 2>&1 & copier=$!
    wait_for "grep -q '^window $1 100x100 at' '$log'"
    at=$(sed -n "s/^window $1 100x100 at //p" "$log")
    point $((at + 50)),$((at + 50)) down up
    says "$1" '^copied'
}
# Ends the one that copied, without a word, and waits for what is there instead.
gone() { kill -KILL "$copier"; wait "$copier" 2> /dev/null || true; }
# <name>: a window that pastes all there is into a folder of that name.
pastes() {
    mkdir "$work/$1"
    "$client" pastes "$1" "$work/$1" > "$work/said-$1" 2>&1 & paster=$!
    says "$1" 'paste'
}
same() { wait_for "cmp -s '$1' '$work/$2'"; }

printf 'a pelican, and a na\xc3\xafve one' > "$work/text"
echo '<b>a pelican</b>' > "$work/html"
echo 'file:///home/jinx/a%20b.txt' > "$work/list"
# More than a pipe holds, many times over.
head -c 9000000 /dev/urandom > "$work/png"
: > "$work/bmp"

# What is there to paste is told to who has the keyboard: there has to be one.
wtype -s 600000 & keyboard=$!

copies all "text/plain=$work/text" "UTF8_STRING=$work/text" "text/html=$work/html" "text/uri-list=$work/list" "image/png=$work/png" "image/bmp=$work/bmp"
wait_for "grep -q '^copied: 5 kinds kept' '$log'"
# A picture is not asked for in each format, nor a text by each name.
! grep -q 'gave image/bmp\|gave text/plain' "$work/said-all" || fail 'it was asked for the same twice'
gone
wait_for "grep -q '^copied: its application is gone' '$log'"
pastes first
same "$work/text" first/text_plain
same "$work/text" first/UTF8_STRING
same "$work/html" first/text_html
same "$work/list" first/text_uri-list
same "$work/png" first/image_png
[ ! -e "$work/first/image_bmp" ] || fail 'a kind was offered that is not kept'
# It stays for another, and again.
kill "$paster"
pastes second
same "$work/png" second/image_png
kill "$paster"

# A file where a pipe should be is no harm, nor one who does not read: it goes on.
for how in files shut; do
    mkdir "$work/$how"
    "$client" pastes "$how" "$work/$how" "$how" > "$work/said-$how" 2>&1 & paster=$!
    says "$how" '^to paste'
    kill "$paster"
done
pastes after
same "$work/png" after/image_png
kill "$paster"

# One that has emptied it has nothing to be kept, nor has what was there before.
copies emptied "text/plain=$work/text"
wait_for "[ \"\$(grep -c '^copied: 1 kinds kept' '$log')\" = 1 ]"
point $((at + 50)),$((at + 50)) down3 up3
says emptied '^emptied'
gone
pastes third
says third '^nothing to paste'
kill "$paster"

# A password stays nowhere.
copies vault "text/plain=$work/text" "x-kde-passwordManagerHint=$work/text"
gone
pastes fourth
says fourth '^nothing to paste'
kill "$paster"
! grep -q '^gave' "$work/said-vault" || fail 'it was asked for a password'

# One that hangs in the middle: what had come whole is kept, and nothing of the rest.
copies hung "text/plain=$work/text" text/html
says hung '^asked for text/html'
gone
pastes fifth
same "$work/text" fifth/text_plain
[ ! -e "$work/fifth/text_html" ] || fail 'something was made up'
kill "$paster"

# What is too much is the application's alone, and its other kinds are kept.
head -c 70000000 /dev/zero > "$work/much"
copies much "image/png=$work/much" "text/plain=$work/text"
wait_for "grep -q '^copied: too much to keep' '$log'"
pastes sixth
wait_for "[ \"\$(stat -c %s '$work/sixth/image_png' 2> /dev/null)\" = 70000000 ]"
kill "$paster"
gone
pastes seventh
same "$work/text" seventh/text_plain
[ ! -e "$work/seventh/image_png" ] || fail 'what is too much was kept'

# What is copied while there is more to come of what was: that one is not ended by
# it, and nothing of it is taken for this.
head -c 60000000 /dev/zero > "$work/long"
copies twice "image/png=$work/long" "text/plain=$work/text"
point $((at + 50)),$((at + 50)) down up
wait_for "[ \"\$(grep -c '^gave' '$work/said-twice')\" = 3 ]"
kill -0 "$copier" || fail 'it was ended'
gone

# Only what has the keyboard hears that there is something.
copies last "text/html=$work/html"
wait_for "[ \"\$(grep -c '^copied: 1 kinds kept, 17 bytes' '$log')\" = 1 ]"
! grep -q 'text/html"\]' "$work/said-seventh" || fail 'one in the background was given it'
gone
kill "$paster"
echo 'clipboard: what is copied stays, whole or not at all'
kill "$keyboard"
stop
