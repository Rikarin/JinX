# shellcheck shell=bash
# jinx-approval — an administrator says yes with their password, from
# src/Approvals: what answers under polkit's name on the bus, what checks the
# password, what asks for it in a terminal, and sudo.

RECIPE_SOURCE=""
RECIPE_SABLE="Approvals Approval Accounts Services DBus ServiceHost Bundle DBusTesting"
RECIPE_DEPENDS="glibc-runtime llvm-runtime libxcrypt linux-pam jinx-libraries dbus systemd"

jinx_build() {
    local program
    for program in jinx-approval jinx-check-password pkttyagent sudo; do
        jinx_sable_build Approvals "$program"
    done
    # Nothing for a person to start.
    install -d "$DESTDIR/usr/lib/jinx"
    mv "$DESTDIR/usr/bin/jinx-check-password" "$DESTDIR/usr/lib/jinx/"

    # Without a session: this is a question, and no login.
    install -D -m 644 "$RECIPE_DIR/jinx-approval.pam" "$DESTDIR/usr/lib/pam.d/jinx-approval"
    install -D -m 644 -t "$DESTDIR/usr/lib/systemd/system" "$RECIPE_DIR/jinx-approval.service"
    install -D -m 644 "$RECIPE_DIR/patience.conf" "$DESTDIR/usr/lib/systemd/system.conf.d/jinx-approval.conf"
    install -D -m 644 -t "$DESTDIR/usr/share/dbus-1/system-services" \
        "$RECIPE_DIR"/{io.jinx.Approval,org.freedesktop.PolicyKit1}.service
    install -D -m 644 -t "$DESTDIR/usr/share/dbus-1/system.d" "$RECIPE_DIR/io.jinx.Approval.conf"
    install -D -m 644 -t "$DESTDIR/usr/share/zsh/site-functions" "$RECIPE_DIR/_sudo"
}

jinx_check() {
    local said program module
    for program in bin/jinx-approval bin/pkttyagent bin/sudo lib/jinx/jinx-check-password; do
        jinx_check_program "$DESTDIR/usr/$program"
        # None of them has more rights than who starts it.
        [ ! -u "$DESTDIR/usr/$program" ] || { echo "jinx-approval: $program is setuid" >&2; return 1; }
    done
    while read -r _ _ module _; do
        [ -e "$SYSROOT/usr/lib/security/$module" ] \
            || { echo "jinx-approval: $module is not in the sysroot" >&2; return 1; }
    done < "$DESTDIR/usr/lib/pam.d/jinx-approval"
    # sudo is run0, and what run0 asks for is an action of systemd's.
    [ -e "$SYSROOT/usr/bin/run0" ] && [ -e "$SYSROOT/usr/share/polkit-1/actions/org.freedesktop.systemd1.policy" ] \
        || { echo 'jinx-approval: no run0, or no actions of systemd' >&2; return 1; }

    # It runs, up to where it finds no bus.
    said="$(DBUS_SYSTEM_BUS_ADDRESS=unix:path=/nonexistent \
        "$QEMU" -L "$SYSROOT" "$DESTDIR/usr/bin/jinx-approval" 2>&1 || true)"
    [[ "$said" == *'a service did not start'* ]] \
        || { echo "jinx-approval: does not run: $said" >&2; return 1; }
}
