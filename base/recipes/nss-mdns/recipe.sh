# shellcheck shell=bash
# nss-mdns: every program gets the addresses of names that end in .local, by asking Avahi.
# glibc-runtime's nsswitch.conf names it.

RECIPE_SOURCE="nss-mdns"
RECIPE_DEPENDS="glibc-runtime avahi"

jinx_build() {
    "$SRCDIR/configure" \
        --host="$TARGET_TRIPLE" \
        --prefix=/usr \
        --libdir=/usr/lib \
        --localstatedir=/var \
        --runstatedir=/run \
        --disable-tests

    make -j"$JOBS"
    make DESTDIR="$DESTDIR" install
    rm -f "$DESTDIR"/usr/lib/*.la
}

jinx_check() {
    local symbols
    symbols="$(llvm-nm -D --defined-only "$DESTDIR/usr/lib/libnss_mdns_minimal.so.2")"
    [[ "$symbols" == *_nss_mdns_minimal_gethostbyname4_r* ]] || { echo 'nss-mdns: glibc would not find it' >&2; return 1; }
}
