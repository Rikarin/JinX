#!/usr/bin/env bash
# The pins in base/sources.json.
#
#   scripts/update-sources.sh --verify [name...]   download what is not cached
#                                                  and check every sha256
#   scripts/update-sources.sh <name>...            record the sha256 of what the
#                                                  pinned URL serves now, after
#                                                  a version was changed
set -euo pipefail

cd "$(dirname "$0")/.."

export JINX_SOURCES_MANIFEST="$PWD/base/sources.json" JINX_SOURCES="$PWD/.cache/sources"

verify=0
case "${1:-}" in
    --verify) verify=1; shift ;;
    ''|-h|--help) sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
esac

if ! command -v sha256sum >/dev/null; then
    # shellcheck disable=SC2120  # jinx-fetch, a child process, passes them
    sha256sum() { shasum -a 256 "$@"; }
    export -f sha256sum
fi

if [ "$verify" -eq 1 ]; then
    # shellcheck disable=SC2046  # one name per word is the point
    [ $# -gt 0 ] || set -- $(jq -r '.sources | keys[]' "$JINX_SOURCES_MANIFEST")
    # All of them are tried, so that one run lists every bad pin.
    if printf '%s\n' "$@" | xargs -P 6 -n 1 bash docker/scripts/jinx-fetch >/dev/null; then
        printf '%d pins verified\n' "$#"
    else
        echo 'update-sources.sh: at least one pin did not verify' >&2
        exit 1
    fi
    exit 0
fi

for name in "$@"; do
    url="$(bash docker/scripts/jinx-fetch --url "$name" 2>/dev/null)" || {
        # Without a digest jinx-fetch refuses to resolve; give it a placeholder.
        jq --arg n "$name" '.sources[$n].sha256 //= "unknown"' "$JINX_SOURCES_MANIFEST" > .cache/sources.json.new
        mv .cache/sources.json.new "$JINX_SOURCES_MANIFEST"
        url="$(bash docker/scripts/jinx-fetch --url "$name")"
    }
    new="$(curl --fail --location --silent --show-error --retry 3 "$url" | sha256sum | cut -d' ' -f1)"
    old="$(jq -r --arg n "$name" '.sources[$n].sha256' "$JINX_SOURCES_MANIFEST")"
    jq --arg n "$name" --arg s "$new" '.sources[$n].sha256 = $s' "$JINX_SOURCES_MANIFEST" > .cache/sources.json.new
    mv .cache/sources.json.new "$JINX_SOURCES_MANIFEST"
    printf '%s: %s -> %s\n' "$name" "$old" "$new"
    echo "  Compare it with what upstream publishes before committing it."
done
