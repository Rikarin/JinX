#!/usr/bin/env bash
# Generates the binding, builds the trial and tests it. In the container of
# docker/compositor-trial.Dockerfile.
set -euo pipefail
cd "$(dirname "$0")/.."

sable fmt --check package.sb src/trial/*.sb
src/wlroots/generate.sh
sable build
sable build --release
for profile in dev release; do
    echo "== $profile"
    tests/layout.sh "target/$profile/compositor-trial"
    # More than once: a client may ask for the keyboard late.
    for _ in 1 2 3 4 5; do tests/windows.sh "target/$profile/compositor-trial"; done
done
