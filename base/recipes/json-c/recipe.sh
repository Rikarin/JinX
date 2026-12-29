# shellcheck shell=bash
# json-c — JSON in C. cryptsetup keeps the metadata of a LUKS2 volume as JSON,
# and nothing else here uses it.

RECIPE_SOURCE="json-c"
RECIPE_DEPENDS="glibc-runtime"

jinx_build() {
    cmake -G Ninja -S "$SRCDIR" -B "$BUILDDIR" \
        -DCMAKE_TOOLCHAIN_FILE="$CMAKE_TOOLCHAIN" \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX=/usr \
        -DCMAKE_INSTALL_LIBDIR=lib \
        -DBUILD_STATIC_LIBS=OFF \
        -DBUILD_TESTING=OFF \
        -DBUILD_APPS=OFF \
        -DDISABLE_EXTRA_LIBS=ON
    cmake --build "$BUILDDIR" -j "$JOBS"
    DESTDIR="$DESTDIR" cmake --install "$BUILDDIR"
}

jinx_check() {
    [ -e "$DESTDIR/usr/lib/libjson-c.so.5" ] || { echo 'json-c: libjson-c.so.5 missing' >&2; return 1; }
}
