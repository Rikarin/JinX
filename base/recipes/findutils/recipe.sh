# shellcheck shell=bash
# findutils: find and xargs, GNU's.

RECIPE_SOURCE="findutils"
RECIPE_DEPENDS="glibc-runtime"

jinx_build() {
    CFLAGS=-O2 LDFLAGS=-s "$SRCDIR/configure" \
        --host="$TARGET_TRIPLE" \
        --prefix=/usr \
        --disable-nls \
        --without-selinux

    # Not locate, for which there is no switch: it needs a database that
    # something would have to refresh every night.
    make -j"$JOBS" -C gl
    make -j"$JOBS" -C lib
    make -j"$JOBS" -C find
    make -j"$JOBS" -C xargs
    make -C find DESTDIR="$DESTDIR" install
    make -C xargs DESTDIR="$DESTDIR" install
}

jinx_check() {
    jinx_check_program "$DESTDIR/usr/bin/find" "$DESTDIR/usr/bin/xargs" || return 1

    local out
    out="$("$QEMU" -L "$SYSROOT" "$DESTDIR/usr/bin/find" "$DESTDIR/usr/bin" -name 'xarg?' -printf '%f')"
    [ "$out" = 'xargs' ] || { echo "findutils: expected xargs, got '$out'" >&2; return 1; }
}
