#!/usr/bin/env bash
# Generates the binding and the protocols, builds the trial and tests it. In
# the container of docker/compositor-trial.Dockerfile.
# usage: run.sh <protocol directory> <jinx-wl-demo's demo.c>
set -euo pipefail
cd "$(dirname "$0")/.."

sable fmt --check package.sb src/trial/*.sb src/client/*.sb ../protocol-scanner/package.sb ../protocol-scanner/src/*.sb
src/wlroots/generate.sh
(cd ../protocol-scanner && sable build)
mkdir -p src/trial/Generated
for protocol in jinx-shell-v1 jinx-menu-v1; do
    ../protocol-scanner/target/dev/protocol-scanner "$1/$protocol.xml" "src/trial/Generated/$protocol.sb"
done
sable build
sable build --release
demo=$(mktemp)
tests/build-demo.sh "$2" "$1" "$demo"
for profile in dev release; do
    echo "== $profile"
    tests/layout.sh "target/$profile/compositor-trial"
    # More than once: a client may ask for the keyboard late.
    for _ in 1 2 3 4 5; do
        tests/windows.sh "target/$profile/compositor-trial"
        tests/extensions.sh "target/$profile/compositor-trial" "target/$profile/trial-client" "$demo"
    done
done
