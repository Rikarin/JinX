# shellcheck shell=bash
# procps: ps, pgrep, pkill, top, free and uptime.
#
# zsh completes `kill` from what ps says, and coreutils leaves uptime to this.

RECIPE_SOURCE="procps"
RECIPE_DEPENDS="glibc-runtime ncurses"

jinx_build() {
    # kill is util-linux's. w lists who is logged in from a file that nothing
    # here writes.
    CFLAGS=-O2 LDFLAGS=-s "$SRCDIR/configure" \
        --host="$TARGET_TRIPLE" \
        --prefix=/usr \
        --sbindir=/usr/bin \
        --disable-static \
        --disable-nls \
        --disable-kill \
        --disable-w \
        --disable-pidwait \
        --disable-numa \
        --disable-libselinux \
        --without-systemd \
        --without-elogind \
        ac_cv_func_malloc_0_nonnull=yes \
        ac_cv_func_realloc_0_nonnull=yes

    make -j"$JOBS"
    make DESTDIR="$DESTDIR" install

    # Nothing is built against its library, and its pages come in ten languages.
    rm -rf "${DESTDIR:?}/usr/include" "${DESTDIR:?}/usr/lib/pkgconfig" \
           "${DESTDIR:?}/usr/share/doc" "${DESTDIR:?}"/usr/lib/libproc2.{la,so}
    find "$DESTDIR/usr/share/man" -mindepth 1 -maxdepth 1 ! -name 'man[1-8]' -exec rm -r {} +
    rm -rf "${DESTDIR:?}/usr/share/man/man3"
}

jinx_check() {
    jinx_check_program "$DESTDIR/usr/bin/ps" "$DESTDIR/usr/bin/top" || return 1

    # This very shell, found by its number.
    local out
    out="$(LD_LIBRARY_PATH="$DESTDIR/usr/lib" "$QEMU" -L "$SYSROOT" \
        -E LD_LIBRARY_PATH="$DESTDIR/usr/lib" "$DESTDIR/usr/bin/ps" -o pid= -p $$)"
    [ "${out// /}" = "$$" ] || { echo "procps: expected $$, got '$out'" >&2; return 1; }

    [ ! -e "$DESTDIR/usr/bin/kill" ] \
        || { echo 'procps: installed kill, which belongs to util-linux' >&2; return 1; }
}
