# shellcheck shell=bash
# sed: GNU's, as every Linux script expects it (`sed -i` with no argument).

RECIPE_SOURCE="sed"
RECIPE_DEPENDS="glibc-runtime"

jinx_build() {
    # ACLs and attributes are what `sed -i` would copy to the new file. That
    # wants libacl and libattr, which the image does not have.
    CFLAGS=-O2 LDFLAGS=-s "$SRCDIR/configure" \
        --host="$TARGET_TRIPLE" \
        --prefix=/usr \
        --disable-nls \
        --disable-acl \
        --disable-xattr \
        --without-selinux \
        --without-libsmack

    make -j"$JOBS"
    make DESTDIR="$DESTDIR" install

    rm -rf "${DESTDIR:?}/usr/share/info"
}

jinx_check() {
    jinx_check_program "$DESTDIR/usr/bin/sed" || return 1

    local out
    out="$(echo 'a-b' | "$QEMU" -L "$SYSROOT" "$DESTDIR/usr/bin/sed" -E 's/(.)-(.)/\2\1/')"
    [ "$out" = 'ba' ] || { echo "sed: expected ba, got '$out'" >&2; return 1; }
}
