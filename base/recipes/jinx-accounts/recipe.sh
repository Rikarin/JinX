# shellcheck shell=bash
# jinx-accounts — who may log in: adds, changes and removes people over the
# system's D-Bus, from src/Accounts. As jinx-system-info, it is started by a call.

RECIPE_SOURCE=""
RECIPE_SABLE="Accounts Services DBus ServiceHost Bundle DBusTesting"
RECIPE_DEPENDS="glibc-runtime llvm-runtime libxcrypt jinx-libraries dbus"

jinx_build() {
    jinx_sable_build Accounts jinx-accounts
    install -d "$DESTDIR/usr/lib/systemd/system" \
               "$DESTDIR/usr/share/dbus-1/system-services" \
               "$DESTDIR/usr/share/dbus-1/system.d"
    install -m 644 "$RECIPE_DIR/jinx-accounts.service" "$DESTDIR/usr/lib/systemd/system/"
    install -m 644 "$RECIPE_DIR/io.jinx.Accounts.service" "$DESTDIR/usr/share/dbus-1/system-services/"
    install -m 644 "$RECIPE_DIR/io.jinx.Accounts.conf" "$DESTDIR/usr/share/dbus-1/system.d/"
    # What an administrator says yes to (jinx-approval).
    install -D -m 644 -t "$DESTDIR/usr/share/polkit-1/actions" "$RECIPE_DIR/io.jinx.Accounts.policy"
    install -D -m 644 -t "$DESTDIR/usr/share/zsh/site-functions" "$RECIPE_DIR/_jinx-accounts"
}

jinx_check() {
    local said
    jinx_check_program "$DESTDIR/usr/bin/jinx-accounts"

    # It runs, up to where it finds no bus.
    said="$(DBUS_SYSTEM_BUS_ADDRESS=unix:path=/nonexistent \
        "$QEMU" -L "$SYSROOT" "$DESTDIR/usr/bin/jinx-accounts" 2>&1 || true)"
    [[ "$said" == *'a service did not start'* ]] \
        || { echo "jinx-accounts: does not run: $said" >&2; return 1; }
}
