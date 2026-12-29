# shellcheck shell=bash
# awk: Kernighan's own, which macOS and the BSDs have.
#
# It is POSIX awk with UTF-8 and little else. gawk is several times the size,
# for extensions that a portable script does not use, and mawk has no UTF-8.

RECIPE_SOURCE="awk"
RECIPE_DEPENDS="glibc-runtime"

jinx_build() {
    # The makefile builds where the source is, and that is shared.
    cp -a "$SRCDIR/." "$BUILDDIR/"

    # maketab writes a table as this is built, so it is for the build machine.
    make -j"$JOBS" CC="$CC" HOSTCC=gcc CFLAGS="-O2 -s"

    install -D -m755 a.out "$DESTDIR/usr/bin/awk"
    install -D -m644 awk.1 "$DESTDIR/usr/share/man/man1/awk.1"
}

jinx_check() {
    jinx_check_program "$DESTDIR/usr/bin/awk" || return 1

    local out
    out="$(echo 'a 20 22' | "$QEMU" -L "$SYSROOT" "$DESTDIR/usr/bin/awk" '{ print $2 + $3 }')"
    [ "$out" = '42' ] || { echo "awk: expected 42, got '$out'" >&2; return 1; }
}
