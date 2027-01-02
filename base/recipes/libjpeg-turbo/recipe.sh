# shellcheck shell=bash
# libjpeg-turbo: pictures in PDF files, for Poppler and qpdf. Ours are read in Sable.

RECIPE_SOURCE="libjpeg-turbo"
RECIPE_DEPENDS="glibc-runtime"

jinx_build() {
    # On x86_64 its faster code is assembly for nasm, which the build container has not,
    # and a page is printed without it as well. That of arm64 is C.
    cmake -G Ninja -S "$SRCDIR" -B "$BUILDDIR" \
        -DCMAKE_TOOLCHAIN_FILE="$CMAKE_TOOLCHAIN" \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX=/usr \
        -DCMAKE_INSTALL_LIBDIR=lib \
        -DENABLE_STATIC=OFF \
        -DWITH_TURBOJPEG=OFF \
        -DWITH_TOOLS=OFF \
        -DWITH_TESTS=OFF \
        -DREQUIRE_SIMD=OFF

    cmake --build "$BUILDDIR" -j "$JOBS"
    DESTDIR="$DESTDIR" cmake --install "$BUILDDIR"
    rm -rf "${DESTDIR:?}/usr/bin" "${DESTDIR:?}/usr/share/man" "${DESTDIR:?}/usr/share/doc"
}

jinx_check() {
    [ -e "$DESTDIR/usr/lib/libjpeg.so.62" ] || { echo 'libjpeg-turbo: libjpeg.so.62 missing' >&2; return 1; }
}
