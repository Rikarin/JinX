# shellcheck shell=bash
# Poppler: the pages of a PDF file as pictures, for printers that take nothing else.

RECIPE_SOURCE="poppler"
RECIPE_DEPENDS="glibc-runtime llvm-runtime zlib freetype fontconfig libjpeg-turbo openjpeg lcms2"

jinx_build() {
    # The C++ interface is what the filters have. Signatures, attachments of the web and
    # the interfaces for other desktops print nothing.
    cmake -G Ninja -S "$SRCDIR" -B "$BUILDDIR" \
        -DCMAKE_TOOLCHAIN_FILE="$CMAKE_TOOLCHAIN" \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX=/usr \
        -DCMAKE_INSTALL_LIBDIR=lib \
        -DENABLE_CPP=ON \
        -DENABLE_LIBJPEG=ON \
        -DENABLE_LIBOPENJPEG=ON \
        -DENABLE_LCMS=ON \
        -DENABLE_UTILS=OFF \
        -DENABLE_GLIB=OFF \
        -DENABLE_GOBJECT_INTROSPECTION=OFF \
        -DENABLE_QT5=OFF \
        -DENABLE_QT6=OFF \
        -DENABLE_BOOST=OFF \
        -DENABLE_BROTLI=OFF \
        -DENABLE_LIBCURL=OFF \
        -DENABLE_LIBTIFF=OFF \
        -DENABLE_NSS3=OFF \
        -DENABLE_GPGME=OFF \
        -DENABLE_HARFBUZZ=OFF \
        -DRUN_GPERF_IF_PRESENT=OFF \
        -DCMAKE_DISABLE_FIND_PACKAGE_PNG=ON \
        -DCMAKE_DISABLE_FIND_PACKAGE_Cairo=ON \
        -DBUILD_CPP_TESTS=OFF \
        -DBUILD_MANUAL_TESTS=OFF

    cmake --build "$BUILDDIR" -j "$JOBS"
    DESTDIR="$DESTDIR" cmake --install "$BUILDDIR"
}

jinx_check() {
    [ -e "$DESTDIR/usr/lib/libpoppler-cpp.so" ] && [ -e "$DESTDIR/usr/lib/pkgconfig/poppler-cpp.pc" ] \
        || { echo 'poppler: no interface for the filters of CUPS' >&2; return 1; }
}
