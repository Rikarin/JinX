# shellcheck shell=bash
# jinx-bluetooth — Bluetooth on this computer: has BlueZ do what the user wants over the
# system's D-Bus, and asks the user what a pairing needs, from src/Bluetooth.

RECIPE_SOURCE=""
RECIPE_SABLE="Bluetooth Services DBus ServiceHost Bundle DBusTesting"
RECIPE_DEPENDS="glibc-runtime llvm-runtime jinx-libraries dbus systemd bluez"

jinx_build() {
    jinx_sable_build Bluetooth jinx-bluetooth
    install -D -m 644 -t "$DESTDIR/usr/lib/systemd/system" "$RECIPE_DIR/jinx-bluetooth.service"
    install -D -m 644 -t "$DESTDIR/usr/share/dbus-1/system-services" "$RECIPE_DIR/io.jinx.Bluetooth.service"
    install -D -m 644 -t "$DESTDIR/usr/share/dbus-1/system.d" "$RECIPE_DIR/io.jinx.Bluetooth.conf"
    install -D -m 644 -t "$DESTDIR/usr/share/zsh/site-functions" "$RECIPE_DIR/_jinx-bluetooth"
}

jinx_check() {
    local said
    jinx_check_program "$DESTDIR/usr/bin/jinx-bluetooth"

    # It runs, up to where it finds no bus.
    said="$(DBUS_SYSTEM_BUS_ADDRESS=unix:path=/nonexistent \
        "$QEMU" -L "$SYSROOT" "$DESTDIR/usr/bin/jinx-bluetooth" 2>&1 || true)"
    [[ "$said" == *'a service did not start'* ]] \
        || { echo "jinx-bluetooth: does not run: $said" >&2; return 1; }
}
