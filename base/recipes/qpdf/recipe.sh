# shellcheck shell=bash
# qpdf: the pages of a PDF file, chosen, turned and put several on a sheet by the filters
# of CUPS.

RECIPE_SOURCE="qpdf"
RECIPE_DEPENDS="glibc-runtime llvm-runtime zlib libjpeg-turbo"

jinx_build() {
    # Its own cryptography is for reading files, and OpenSSL's for what it writes, which
    # is nothing encrypted here.
    cmake -G Ninja -S "$SRCDIR" -B "$BUILDDIR" \
        -DCMAKE_TOOLCHAIN_FILE="$CMAKE_TOOLCHAIN" \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX=/usr \
        -DCMAKE_INSTALL_LIBDIR=lib \
        -DBUILD_STATIC_LIBS=OFF \
        -DBUILD_DOC=OFF \
        -DINSTALL_EXAMPLES=OFF \
        -DINSTALL_MANUAL=OFF \
        -DUSE_IMPLICIT_CRYPTO=OFF \
        -DREQUIRE_CRYPTO_NATIVE=ON

    cmake --build "$BUILDDIR" -j "$JOBS" --target libqpdf
    DESTDIR="$DESTDIR" cmake --install "$BUILDDIR" --component lib
    DESTDIR="$DESTDIR" cmake --install "$BUILDDIR" --component dev
}

jinx_check() {
    local library
    library="$(compgen -G "$DESTDIR/usr/lib/libqpdf.so.*")" || true
    [ -n "$library" ] && [ -e "$DESTDIR/usr/lib/pkgconfig/libqpdf.pc" ] || { echo 'qpdf: its library is missing' >&2; return 1; }
}
