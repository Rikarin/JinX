#!/usr/bin/env bash
# Writes what the compositor is built from beside its source: the binding of
# wlroots, and JinX's own protocols.
# usage: generate.sh <protocol directory> [clang arguments for the target...]
set -euo pipefail
protocols=$(cd "$1" && pwd)
shift
cd "$(dirname "$0")"

src/wlroots/generate.sh "$@"
# For this machine, whatever the target is.
(cd ../protocol-scanner && sable build)
mkdir -p src/server/Generated
for name in jinx-shell-v1 jinx-menu-v1; do
    ../protocol-scanner/target/dev/protocol-scanner "$protocols/$name.xml" "src/server/Generated/$name.sb"
done
