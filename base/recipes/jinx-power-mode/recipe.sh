# shellcheck shell=bash
# jinx-power-mode — has the computer save power, for the shell, which says when: over the
# system's D-Bus, from src/PowerMode. As jinx-system-info, it is started by a call.

RECIPE_SOURCE=""
RECIPE_SABLE="PowerMode Services DBus ServiceHost Bundle DBusTesting"
RECIPE_DEPENDS="glibc-runtime llvm-runtime jinx-libraries dbus"

jinx_build() {
    jinx_sable_build PowerMode jinx-power-mode
    install -D -m 644 -t "$DESTDIR/usr/lib/systemd/system" "$RECIPE_DIR/jinx-power-mode.service"
    install -D -m 644 -t "$DESTDIR/usr/share/dbus-1/system-services" "$RECIPE_DIR/io.jinx.PowerMode.service"
    install -D -m 644 -t "$DESTDIR/usr/share/dbus-1/system.d" "$RECIPE_DIR/io.jinx.PowerMode.conf"
}

jinx_check() {
    local said
    jinx_check_program "$DESTDIR/usr/bin/jinx-power-mode"

    # It runs, up to where it finds no bus.
    said="$(DBUS_SYSTEM_BUS_ADDRESS=unix:path=/nonexistent \
        "$QEMU" -L "$SYSROOT" "$DESTDIR/usr/bin/jinx-power-mode" 2>&1 || true)"
    [[ "$said" == *'a service did not start'* ]] \
        || { echo "jinx-power-mode: does not run: $said" >&2; return 1; }
}
