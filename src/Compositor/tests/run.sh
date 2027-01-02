#!/usr/bin/env bash
# Generates what is generated, builds the compositor and tests it. In the
# container of docker/compositor-test.Dockerfile.
# usage: run.sh <protocol directory>
set -euo pipefail
cd "$(dirname "$0")/.."

sable fmt --check package.sb src/server/*.sb src/client/*.sb ../ProtocolScanner/package.sb ../ProtocolScanner/src/*.sb
./generate.sh "$1"
sable build
sable build --release
../WaylandDemo/generate.sh "$1"
(cd ../WaylandDemo && sable fmt --check package.sb src/*.sb && sable build)
demo=../WaylandDemo/target/dev/jinx-wl-demo
for profile in dev release; do
    echo "== $profile"
    program=target/$profile/jinx-compositor client=target/$profile/compositor-test-client
    PROTOCOLS=$1 tests/layout.sh "$program"
    tests/keypad.sh "$program"
    "$program" --compare
    # More than once: a client may ask for the keyboard late.
    for _ in 1 2 3 4 5; do
        # Each has a compositor of its own. Not all at once: their pictures are
        # in /dev/shm, of which a container has 64 MB.
        for group in 'windows pointer touch desktop minimize focus status layers requests frames exchange' 'clipboard blur scale fraction fit spaces overview switch places lock capture machine-keys displays'; do
            running=()
            for test in $group; do
                "tests/$test.sh" "$program" "$client" & running+=($!)
            done

            if [ "${group%% *}" = clipboard ]; then
                tests/extensions.sh "$program" "$client" "$demo" & running+=($!)
            fi

            failed=0
            for test in "${running[@]}"; do wait "$test" || failed=1; done
            [ "$failed" = 0 ]
        done
    done
done
