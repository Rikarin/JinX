# shellcheck shell=bash
# jinx-network — the network of this computer: tells systemd-networkd, iwd and the
# firewall what the user wants over the system's D-Bus, from src/Network, and has the
# settings by which a cable works with none.

RECIPE_SOURCE=""
RECIPE_SABLE="Network Services DBus ServiceHost Bundle DBusTesting"
RECIPE_DEPENDS="glibc-runtime llvm-runtime jinx-libraries dbus systemd iwd nftables iproute2"

jinx_build() {
    jinx_sable_build Network jinx-network
    install -D -m 644 -t "$DESTDIR/usr/lib/systemd/system" \
        "$RECIPE_DIR/jinx-network.service" "$RECIPE_DIR/jinx-network-prepare.service"
    install -D -m 644 -t "$DESTDIR/usr/lib/systemd/network" \
        "$RECIPE_DIR/80-jinx-wired.network" "$RECIPE_DIR/80-jinx-wifi.network"
    install -D -m 644 -t "$DESTDIR/usr/share/dbus-1/system-services" "$RECIPE_DIR/io.jinx.Network.service"
    install -D -m 644 -t "$DESTDIR/usr/share/dbus-1/system.d" "$RECIPE_DIR/io.jinx.Network.conf"
    # What an administrator says yes to (jinx-approval).
    install -D -m 644 -t "$DESTDIR/usr/share/polkit-1/actions" "$RECIPE_DIR/io.jinx.Network.policy"
    install -D -m 644 -t "$DESTDIR/usr/share/zsh/site-functions" "$RECIPE_DIR/_jinx-network"
}

jinx_check() {
    local said
    jinx_check_program "$DESTDIR/usr/bin/jinx-network"

    # It runs, up to where it finds no bus.
    said="$(DBUS_SYSTEM_BUS_ADDRESS=unix:path=/nonexistent \
        "$QEMU" -L "$SYSROOT" "$DESTDIR/usr/bin/jinx-network" 2>&1 || true)"
    [[ "$said" == *'a service did not start'* ]] \
        || { echo "jinx-network: does not run: $said" >&2; return 1; }
}
