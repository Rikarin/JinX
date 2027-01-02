# shellcheck shell=bash
# jinx-printing — what the user prints: what a printer can do, and how far it is, from
# src/Printing. What prints is CUPS, and who finds printers is jinx-nearby.

RECIPE_SOURCE=""
RECIPE_SABLE="Printing Services DBus Bundle ServiceHost DBusTesting"
RECIPE_DEPENDS="glibc-runtime llvm-runtime jinx-libraries dbus cups cups-filters jinx-nearby"

jinx_build() {
    jinx_sable_build Printing jinx-printing
    install -D -m 644 -t "$DESTDIR/usr/lib/systemd/user" "$RECIPE_DIR/jinx-printing.service"
    install -D -m 644 -t "$DESTDIR/usr/share/dbus-1/services" "$RECIPE_DIR/io.jinx.Printing.service"
}

jinx_check() {
    local said
    jinx_check_program "$DESTDIR/usr/bin/jinx-printing"

    # It runs, up to where it finds no bus.
    said="$(env -u DBUS_SESSION_BUS_ADDRESS XDG_RUNTIME_DIR=/nonexistent \
        "$QEMU" -L "$SYSROOT" "$DESTDIR/usr/bin/jinx-printing" 2>&1 || true)"
    [[ "$said" == *'a service did not start'* ]] \
        || { echo "jinx-printing: does not start: $said" >&2; return 1; }
}
