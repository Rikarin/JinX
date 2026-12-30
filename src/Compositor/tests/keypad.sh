#!/usr/bin/env bash
# The keypad types its digits though Num Lock is off, as it is at first.
# usage: keypad.sh <program>
set -euo pipefail
typed=$("$1" --keypad)
[ "$typed" = '789-456+1230.' ] || { echo "keypad: it types '$typed'" >&2; exit 1; }
echo 'keypad: digits, whatever Num Lock says'
