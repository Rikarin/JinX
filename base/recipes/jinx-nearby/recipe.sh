# shellcheck shell=bash
# jinx-nearby — the local network: what this computer is called there, who else is there
# and what is offered, by Avahi over the system's D-Bus, from src/Nearby.

RECIPE_SOURCE=""
RECIPE_SABLE="Nearby Services DBus ServiceHost Bundle DBusTesting"
RECIPE_DEPENDS="glibc-runtime llvm-runtime jinx-libraries dbus systemd avahi nss-mdns nftables"

jinx_build() {
    jinx_sable_build Nearby jinx-nearby
    install -D -m 644 -t "$DESTDIR/usr/lib/systemd/system" \
        "$RECIPE_DIR/jinx-nearby.service" "$RECIPE_DIR/jinx-nearby-prepare.service"
    install -D -m 644 -t "$DESTDIR/usr/share/jinx" "$RECIPE_DIR/nearby.nft"
    install -D -m 644 -t "$DESTDIR/usr/share/dbus-1/system-services" "$RECIPE_DIR/io.jinx.Nearby.service"
    install -D -m 644 -t "$DESTDIR/usr/share/dbus-1/system.d" "$RECIPE_DIR/io.jinx.Nearby.conf"
    # What an administrator says yes to (jinx-approval).
    install -D -m 644 -t "$DESTDIR/usr/share/polkit-1/actions" "$RECIPE_DIR/io.jinx.Nearby.policy"
    install -D -m 644 -t "$DESTDIR/usr/share/zsh/site-functions" "$RECIPE_DIR/_jinx-nearby"
}

jinx_check() {
    local said
    jinx_check_program "$DESTDIR/usr/bin/jinx-nearby"

    # It runs, up to where it finds no bus.
    said="$(DBUS_SYSTEM_BUS_ADDRESS=unix:path=/nonexistent \
        "$QEMU" -L "$SYSROOT" "$DESTDIR/usr/bin/jinx-nearby" 2>&1 || true)"
    [[ "$said" == *'a service did not start'* ]] \
        || { echo "jinx-nearby: does not run: $said" >&2; return 1; }
}
