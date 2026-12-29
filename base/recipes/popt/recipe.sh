# shellcheck shell=bash
# popt — reads the options of cryptsetup's programs.

RECIPE_SOURCE="popt"
RECIPE_DEPENDS="glibc-runtime"

jinx_build() {
    "$SRCDIR/configure" \
        --host="$TARGET_TRIPLE" \
        --prefix=/usr \
        --libdir=/usr/lib \
        --disable-static \
        --disable-nls

    make -j"$JOBS"
    make DESTDIR="$DESTDIR" install
    rm -f "$DESTDIR"/usr/lib/*.la
}

jinx_check() {
    [ -e "$DESTDIR/usr/lib/libpopt.so.0" ] || { echo 'popt: libpopt.so.0 missing' >&2; return 1; }
}
