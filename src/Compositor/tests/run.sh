#!/usr/bin/env bash
# Generates what is generated, builds the compositor and tests it. In the
# container of docker/compositor-test.Dockerfile.
# usage: run.sh <protocol directory> <jinx-wl-demo's demo.c>
set -euo pipefail
cd "$(dirname "$0")/.."

sable fmt --check package.sb src/server/*.sb src/client/*.sb ../ProtocolScanner/package.sb ../ProtocolScanner/src/*.sb
./generate.sh "$1"
sable build
sable build --release
demo=$(mktemp)
tests/build-demo.sh "$2" "$1" "$demo"
for profile in dev release; do
    echo "== $profile"
    program=target/$profile/jinx-compositor client=target/$profile/compositor-test-client
    PROTOCOLS=$1 tests/layout.sh "$program"
    # More than once: a client may ask for the keyboard late.
    for _ in 1 2 3 4 5; do
        # Each has a compositor of its own.
        tests/windows.sh "$program" & windows=$!
        tests/extensions.sh "$program" "$client" "$demo" & extensions=$!
        tests/pointer.sh "$program" "$client" & pointer=$!
        tests/touch.sh "$program" "$client" & touch=$!
        tests/desktop.sh "$program" "$client" & desktop=$!
        tests/minimize.sh "$program" "$client" & minimize=$!
        tests/focus.sh "$program" "$client" & focus=$!
        tests/status.sh "$program" "$client" & status=$!
        tests/layers.sh "$program" "$client" & layers=$!
        tests/blur.sh "$program" "$client" & blur=$!
        tests/scale.sh "$program" "$client" & scale=$!
        failed=0
        for test in $windows $extensions $pointer $touch $desktop $minimize $focus $status $layers $blur $scale; do wait "$test" || failed=1; done
        [ "$failed" = 0 ]
    done
done
