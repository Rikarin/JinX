#!/usr/bin/env bash
# Writes the Sable that speaks the protocol only the shell may.
# usage: generate.sh <protocol directory>
set -euo pipefail
protocols=$(cd "$1" && pwd)
cd "$(dirname "$0")"
(cd ../ProtocolScanner && sable build)
mkdir -p src/Generated
../ProtocolScanner/target/dev/protocol-scanner client "$protocols/jinx-desktop-v1.xml" src/Generated/jinx-desktop-v1.sb
