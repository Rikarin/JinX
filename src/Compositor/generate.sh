#!/usr/bin/env bash
# Writes what the compositor is built from beside its source: the binding of
# wlroots, and JinX's own protocols.
# usage: generate.sh <protocol directory> [clang arguments for the target...]
set -euo pipefail
protocols=$(cd "$1" && pwd)
shift
cd "$(dirname "$0")"

src/Wlroots/generate.sh "$protocols" "$@"
# For this machine, whatever the target is.
(cd ../ProtocolScanner && sable build)
mkdir -p src/server/Generated src/client/Generated
for name in jinx-shell-v1 jinx-menu-v1 jinx-desktop-v1 jinx-files-v1 ext-background-effect-v1; do
    for side in server client; do
        ../ProtocolScanner/target/dev/protocol-scanner "$side" "$protocols/$name.xml" "src/$side/Generated/$name.sb"
    done
done
# The compositor's side of these is wlroots'.
published=$(pkg-config --variable=pkgdatadir wayland-protocols)
# Under the sysroot, where the package does not say so.
case $published in "${PKG_CONFIG_SYSROOT_DIR:-}"/*) ;; *) published=$PKG_CONFIG_SYSROOT_DIR$published ;; esac
../ProtocolScanner/target/dev/protocol-scanner client "$published/staging/ext-session-lock/ext-session-lock-v1.xml" src/client/Generated/ext-session-lock-v1.sb
../ProtocolScanner/target/dev/protocol-scanner client "$protocols/wlr-layer-shell-unstable-v1.xml" src/client/Generated/wlr-layer-shell-unstable-v1.sb
