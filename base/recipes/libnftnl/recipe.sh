# shellcheck shell=bash
# libnftnl: the rules of a firewall as the kernel takes them, for nft.

RECIPE_SOURCE="libnftnl"
RECIPE_DEPENDS="glibc-runtime libmnl"

jinx_build() {
    "$SRCDIR/configure" --host="$TARGET_TRIPLE" --prefix=/usr --disable-static
    make -j"$JOBS"
    make DESTDIR="$DESTDIR" install
    rm -f "$DESTDIR"/usr/lib/*.la
}

jinx_check() {
    [ -e "$DESTDIR/usr/lib/libnftnl.so.11" ] || { echo 'libnftnl: libnftnl.so.11 missing' >&2; return 1; }
}
