#!/usr/bin/env bash
# Writes the client's side of JinX's own protocols beside the source.
# usage: generate.sh <protocol directory>
set -euo pipefail
protocols=$(cd "$1" && pwd)
cd "$(dirname "$0")"
# For this machine, whatever the target is.
(cd ../ProtocolScanner && sable build)
mkdir -p src/Generated
for name in jinx-shell-v1 jinx-menu-v1; do
    ../ProtocolScanner/target/dev/protocol-scanner client "$protocols/$name.xml" "src/Generated/$name.sb"
done
