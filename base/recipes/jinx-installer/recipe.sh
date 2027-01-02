# shellcheck shell=bash
# jinx-installer — applications for everybody, from src/Installer.

RECIPE_SOURCE=""
RECIPE_SABLE="Installer Services DBus ServiceHost Bundle"
RECIPE_DEPENDS="glibc-runtime llvm-runtime jinx-libraries dbus systemd"

jinx_build() {
    jinx_sable_build Installer jinx-installer
    install -D -m 644 -t "$DESTDIR/usr/lib/systemd/system" "$RECIPE_DIR/jinx-installer.service"
    install -D -m 644 -t "$DESTDIR/usr/share/dbus-1/system-services" "$RECIPE_DIR/io.jinx.Installer.service"
    install -D -m 644 -t "$DESTDIR/usr/share/dbus-1/system.d" "$RECIPE_DIR/io.jinx.Installer.conf"
    install -D -m 644 -t "$DESTDIR/usr/share/polkit-1/actions" "$RECIPE_DIR/io.jinx.Installer.policy"
}

jinx_check() {
    local said
    jinx_check_program "$DESTDIR/usr/bin/jinx-installer"

    # It runs, up to where it finds no bus.
    said="$(DBUS_SYSTEM_BUS_ADDRESS=unix:path=/nonexistent \
        "$QEMU" -L "$SYSROOT" "$DESTDIR/usr/bin/jinx-installer" 2>&1 || true)"
    [[ "$said" == *'a service did not start'* ]] \
        || { echo "jinx-installer: does not run: $said" >&2; return 1; }
}
