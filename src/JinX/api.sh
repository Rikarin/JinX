#!/usr/bin/env bash
# What the SDK hands out, against what was approved in api.txt.
#
#   src/JinX/api.sh            fails where the two differ, and says how
#   src/JinX/api.sh --approve  writes api.txt again, for the change to be seen
#                              in review
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
work="$(mktemp -d)"
trap 'rm -r "$work"' EXIT

sable doc --locked --json="$work/graph.json" > "$work/said" 2>&1 || { cat "$work/said" >&2; exit 1; }
{
    echo "# The public API of the jinx package. Written by api.sh --approve."
    # What it hands on of other packages is by the module's name alone: their
    # own API is theirs.
    sed -n 's/^public import /import /p' src/JinX.sb
    python3 - "$work/graph.json" <<'PY'
import json, sys
symbols = json.load(open(sys.argv[1]))["symbols"]
print("\n".join(sorted(f"{s['id']}\t{' '.join(s['signature'].split())}" for s in symbols)))
PY
} > "$work/api.txt"

if [ "${1:-}" = --approve ]; then
    cp "$work/api.txt" api.txt
    echo "$(grep -vc '^#' api.txt) entries approved"
elif ! diff -u api.txt "$work/api.txt"; then
    echo "The public API is not what was approved. If it is meant to change, run src/JinX/api.sh --approve." >&2
    exit 1
else
    echo "the public API is as approved"
fi
