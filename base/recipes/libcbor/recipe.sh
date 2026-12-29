# shellcheck shell=bash
# libcbor — CBOR, the encoding a FIDO2 key speaks. For libfido2 alone.

RECIPE_SOURCE="libcbor"
RECIPE_DEPENDS="glibc-runtime"

jinx_build() {
    cmake -G Ninja -S "$SRCDIR" -B "$BUILDDIR" \
        -DCMAKE_TOOLCHAIN_FILE="$CMAKE_TOOLCHAIN" \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX=/usr \
        -DCMAKE_INSTALL_LIBDIR=lib \
        -DBUILD_SHARED_LIBS=ON \
        -DWITH_EXAMPLES=OFF \
        -DWITH_TESTS=OFF
    cmake --build "$BUILDDIR" -j "$JOBS"
    DESTDIR="$DESTDIR" cmake --install "$BUILDDIR"
}

jinx_check() {
    [ -e "$DESTDIR/usr/lib/libcbor.so" ] || { echo 'libcbor: libcbor.so missing' >&2; return 1; }
}
