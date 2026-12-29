# shellcheck shell=bash
# libfido2 — security keys over USB. systemd unlocks a volume with one, and a
# login can ask for one.

RECIPE_SOURCE="libfido2"
RECIPE_DEPENDS="glibc-runtime openssl zlib libcbor libudev"

jinx_build() {
    cmake -G Ninja -S "$SRCDIR" -B "$BUILDDIR" \
        -DCMAKE_TOOLCHAIN_FILE="$CMAKE_TOOLCHAIN" \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX=/usr \
        -DCMAKE_INSTALL_LIBDIR=lib \
        -DUDEV_RULES_DIR=/usr/lib/udev/rules.d \
        -DBUILD_STATIC_LIBS=OFF \
        -DBUILD_EXAMPLES=OFF \
        -DBUILD_MANPAGES=OFF \
        -DBUILD_TESTS=OFF \
        -DBUILD_TOOLS=OFF \
        `# Smart cards, which want a service of their own.` \
        -DUSE_PCSC=OFF
    cmake --build "$BUILDDIR" -j "$JOBS"
    DESTDIR="$DESTDIR" cmake --install "$BUILDDIR"
}

jinx_check() {
    [ -e "$DESTDIR/usr/lib/libfido2.so.1" ] || { echo 'libfido2: libfido2.so.1 missing' >&2; return 1; }
}
