# shellcheck shell=bash
# libudev — systemd's, by itself and before systemd.
#
# libdevmapper and libfido2 link it, and systemd is built with cryptsetup and
# libfido2: a circle, but only through this one small library. So it is built
# from the same source first. The systemd recipe installs the same file again,
# and it is that one which ships.

RECIPE_SOURCE="systemd"
RECIPE_DEPENDS="glibc-runtime libcap util-linux libxcrypt"

jinx_build() {
    # What the library does not use is left to be found or not: nothing else of
    # this build is kept.
    meson setup "$BUILDDIR" "$SRCDIR" \
        --cross-file "$MESON_CROSS" \
        --prefix=/usr \
        --libdir=lib \
        --buildtype=release \
        -Dmode=release \
        -Dauto_features=disabled \
        -Dtests=false

    meson compile -C "$BUILDDIR" -j "$JOBS" udev:shared_library libudev.pc
    DESTDIR="$DESTDIR" meson install -C "$BUILDDIR" --no-rebuild --tags libudev
    # Tagged with libsystemd's own.
    install -D -m 644 "$SRCDIR/src/libudev/libudev.h" "$DESTDIR/usr/include/libudev.h"
    install -D -m 644 "$BUILDDIR/src/libudev/libudev.pc" "$DESTDIR/usr/lib/pkgconfig/libudev.pc"
}

jinx_check() {
    local files
    files="$(cd "$DESTDIR" && find . -name '*.so*' ! -name 'libudev.so*')"
    [ -z "$files" ] || { echo "libudev: more than it: $files" >&2; return 1; }
    [ -e "$DESTDIR/usr/lib/libudev.so.1" ] || { echo 'libudev: libudev.so.1 missing' >&2; return 1; }
}
