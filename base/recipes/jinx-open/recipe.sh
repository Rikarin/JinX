# shellcheck shell=bash
# jinx-open — `open`, from src/Bundle, which starts applications: what is signed,
# whole and trusted, and nothing else. And what notices that one crashed.

RECIPE_SOURCE=""
RECIPE_SABLE="Bundle"
RECIPE_DEPENDS="glibc-runtime llvm-runtime jinx-libraries jinx-gate jinx-as-caller"

jinx_build() {
    jinx_sable_build Bundle open
    jinx_sable_build Bundle jinx-crash-reports
    # Enabled by the jinx-system recipe.
    install -d "$DESTDIR/usr/lib/systemd/system"
    install -m 644 "$RECIPE_DIR"/jinx-{open,crashed}{.socket,@.service} \
                   "$RECIPE_DIR/jinx-crash-reports.service" \
                   "$DESTDIR/usr/lib/systemd/system/"
    install -D -m 644 "$RECIPE_DIR/jinx-pki.conf" "$DESTDIR/usr/lib/tmpfiles.d/jinx-pki.conf"
    install -D -m 644 -t "$DESTDIR/usr/share/zsh/site-functions" "$RECIPE_DIR/_open"
}

jinx_check() {
    local said
    jinx_check_program "$DESTDIR/usr/bin/open" || return 1
    jinx_check_program "$DESTDIR/usr/bin/jinx-crash-reports" || return 1

    # Only what is an application is asked for at all.
    said="$("$QEMU" -L "$SYSROOT" "$DESTDIR/usr/bin/open" /nowhere/None.app 2>&1 || true)"
    [[ "$said" == *'/nowhere/None.app was not opened: it is not there'* ]] \
        || { echo "jinx-open: does not run: $said" >&2; return 1; }
}
