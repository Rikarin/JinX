# shellcheck shell=bash
# OpenJPEG: pictures in JPEG 2000, as scanned books in PDF files have them, for Poppler.

RECIPE_SOURCE="openjpeg"
RECIPE_DEPENDS="glibc-runtime"

jinx_build() {
    cmake -G Ninja -S "$SRCDIR" -B "$BUILDDIR" \
        -DCMAKE_TOOLCHAIN_FILE="$CMAKE_TOOLCHAIN" \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX=/usr \
        -DCMAKE_INSTALL_LIBDIR=lib \
        -DBUILD_SHARED_LIBS=ON \
        -DBUILD_STATIC_LIBS=OFF \
        -DBUILD_CODEC=OFF \
        -DBUILD_TESTING=OFF \
        -DBUILD_DOC=OFF

    cmake --build "$BUILDDIR" -j "$JOBS"
    DESTDIR="$DESTDIR" cmake --install "$BUILDDIR"
}

jinx_check() {
    [ -e "$DESTDIR/usr/lib/libopenjp2.so.7" ] || { echo 'openjpeg: libopenjp2.so.7 missing' >&2; return 1; }
}
