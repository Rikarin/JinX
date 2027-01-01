# shellcheck shell=bash
# jinx-system-info — what system this is, for every program to ask on the
# system's D-Bus, from src/SystemInfo. No unit enables it: the bus has systemd
# start it as it is called, and it stops when nobody asks any more.

RECIPE_SOURCE=""
RECIPE_SABLE="SystemInfo Services DBus ServiceHost Bundle DBusTesting"
RECIPE_DEPENDS="glibc-runtime llvm-runtime jinx-libraries dbus"

jinx_build() {
    jinx_sable_build SystemInfo jinx-system-info
    install -d "$DESTDIR/usr/lib/systemd/system" \
               "$DESTDIR/usr/share/dbus-1/system-services" \
               "$DESTDIR/usr/share/dbus-1/system.d"
    install -m 644 "$RECIPE_DIR/jinx-system-info.service" "$DESTDIR/usr/lib/systemd/system/"
    install -m 644 "$RECIPE_DIR/io.jinx.System.service" "$DESTDIR/usr/share/dbus-1/system-services/"
    install -m 644 "$RECIPE_DIR/io.jinx.System.conf" "$DESTDIR/usr/share/dbus-1/system.d/"
}

jinx_check() {
    local said
    jinx_check_program "$DESTDIR/usr/bin/jinx-system-info"

    # It runs, up to where it finds no bus.
    said="$(DBUS_SYSTEM_BUS_ADDRESS=unix:path=/nonexistent \
        "$QEMU" -L "$SYSROOT" "$DESTDIR/usr/bin/jinx-system-info" 2>&1 || true)"
    [[ "$said" == *'a service did not start'* ]] \
        || { echo "jinx-system-info: does not run: $said" >&2; return 1; }
}
