# shellcheck shell=bash
# jinx-login — who is at the screen, from src/Login: shows the login window, and has
# the desktop of each started and ended.

RECIPE_SOURCE=""
RECIPE_SABLE="Login Accounts Services DBus ServiceHost Bundle DBusTesting"
RECIPE_DEPENDS="glibc-runtime llvm-runtime libxcrypt jinx-libraries dbus linux-pam systemd jinx-approval"

jinx_build() {
    jinx_sable_build Login jinx-login
    # Enabled by the jinx-system recipe.
    install -D -m 644 -t "$DESTDIR/usr/lib/systemd/system" \
        "$RECIPE_DIR"/{jinx-login,jinx-session@,jinx-desktop-ended@}.service
    # The login window is a desktop as well, of an account that is nobody's (34).
    install -D -m 644 "$RECIPE_DIR/login-window.conf" "$DESTDIR/usr/lib/systemd/system/jinx-shell@34.service.d/jinx.conf"
    install -D -m 644 "$RECIPE_DIR/window-keyboard.conf" "$DESTDIR/usr/lib/systemd/system/jinx-compositor@34.service.d/jinx.conf"
    install -D -m 644 "$RECIPE_DIR/session-window.conf" "$DESTDIR/usr/lib/systemd/system/jinx-session@34.service.d/jinx.conf"
    install -D -m 644 -t "$DESTDIR/usr/share/dbus-1/system.d" "$RECIPE_DIR/io.jinx.Login.conf"
    install -D -m 644 "$RECIPE_DIR/jinx-session.pam" "$DESTDIR/usr/lib/pam.d/jinx-session"
}

jinx_check() {
    local said module
    jinx_check_program "$DESTDIR/usr/bin/jinx-login" || return 1
    while read -r _ _ module _; do
        [ -e "$SYSROOT/usr/lib/security/$module" ] \
            || { echo "jinx-login: $module is not in the sysroot" >&2; return 1; }
    done < "$DESTDIR/usr/lib/pam.d/jinx-session"
    # What looks at the passwords.
    [ -e "$SYSROOT/usr/lib/jinx/jinx-check-password" ] \
        || { echo 'jinx-login: no jinx-check-password' >&2; return 1; }

    # It runs, up to where it finds no bus.
    said="$(DBUS_SYSTEM_BUS_ADDRESS=unix:path=/nonexistent \
        "$QEMU" -L "$SYSROOT" "$DESTDIR/usr/bin/jinx-login" 2>&1 || true)"
    [[ "$said" == *'a service did not start'* ]] \
        || { echo "jinx-login: does not run: $said" >&2; return 1; }
}
