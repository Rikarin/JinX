# shellcheck shell=bash
# libmnl: how nft talks to the kernel, by way of libnftnl.

RECIPE_SOURCE="libmnl"
RECIPE_DEPENDS="glibc-runtime"

jinx_build() {
    "$SRCDIR/configure" --host="$TARGET_TRIPLE" --prefix=/usr --disable-static --without-doxygen
    make -j"$JOBS"
    make DESTDIR="$DESTDIR" install
    rm -f "$DESTDIR"/usr/lib/*.la
}

jinx_check() {
    [ -e "$DESTDIR/usr/lib/libmnl.so.0" ] || { echo 'libmnl: libmnl.so.0 missing' >&2; return 1; }
}
