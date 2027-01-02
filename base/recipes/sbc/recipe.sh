# shellcheck shell=bash
# SBC, the codec that every headphone by Bluetooth has, for PipeWire.

RECIPE_SOURCE="sbc"
RECIPE_DEPENDS="glibc-runtime"

jinx_build() {
    # Its tester reads files by a library that is not here.
    "$SRCDIR/configure" \
        --host="$TARGET_TRIPLE" \
        --prefix=/usr \
        --libdir=/usr/lib \
        --disable-static \
        --disable-high-precision \
        --disable-tester \
        --disable-tools

    make -j"$JOBS"
    make DESTDIR="$DESTDIR" install
}

jinx_check() {
    [ -e "$DESTDIR/usr/lib/libsbc.so.1" ] || { echo 'sbc: no library' >&2; return 1; }
}
