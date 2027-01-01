# shellcheck shell=bash
# jinx-as-caller — has the system do things as whoever asks for them, from
# src/AsCaller.

RECIPE_SOURCE=""
RECIPE_SABLE="AsCaller"
RECIPE_DEPENDS="glibc-runtime llvm-runtime jinx-libraries"

jinx_build() {
    jinx_sable_build AsCaller jinx-as-caller
    # Nothing for a person to start.
    install -d "$DESTDIR/usr/lib/jinx"
    mv "$DESTDIR/usr/bin/jinx-as-caller" "$DESTDIR/usr/lib/jinx/"
}

jinx_check() {
    local said
    jinx_check_program "$DESTDIR/usr/lib/jinx/jinx-as-caller" || return 1
    [ ! -u "$DESTDIR/usr/lib/jinx/jinx-as-caller" ] || { echo 'jinx-as-caller: jinx-as-caller is setuid' >&2; return 1; }
    # Whoever is at no socket is nobody.
    said="$("$QEMU" -L "$SYSROOT" "$DESTDIR/usr/lib/jinx/jinx-as-caller" /usr/bin/true 2>&1 < /dev/null || true)"
    [[ "$said" == *'nobody knows who asks'* ]] \
        || { echo "jinx-as-caller: does not run: $said" >&2; return 1; }
}
