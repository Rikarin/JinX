# shellcheck shell=bash
# libarchive, for its tar: the one macOS has.
#
# GNU tar starts a program for every compression, and the image has no gzip.
# This one uses the libraries that are there anyway, finds out by itself what an
# archive is packed with, and reads zip as well.

RECIPE_SOURCE="libarchive"
RECIPE_DEPENDS="glibc-runtime zlib xz zstd"

jinx_build() {
    # A static library: only tar uses it.
    CFLAGS=-O2 LDFLAGS=-s "$SRCDIR/configure" \
        --host="$TARGET_TRIPLE" \
        --prefix=/usr \
        --disable-shared \
        --enable-static \
        --enable-bsdtar=static \
        --disable-bsdcat \
        --disable-bsdcpio \
        --disable-bsdunzip \
        --enable-posix-regex-lib=libc \
        --disable-acl \
        --with-zlib \
        --with-lzma \
        --with-zstd \
        `# Not in the image. For an archive packed with one of these it looks` \
        `# for the program, and says so when there is none.` \
        --without-bz2lib \
        --without-lz4 \
        --without-lzo2 \
        `# For encrypted zip files, checksums in mtree lists, and xar.` \
        --without-libb2 \
        --without-mbedtls \
        --without-nettle \
        --without-openssl \
        --without-xml2 \
        --without-expat

    make -j"$JOBS" bsdtar

    install -D -m755 bsdtar "$DESTDIR/usr/bin/tar"
    ln -s tar "$DESTDIR/usr/bin/bsdtar"
    install -D -m644 "$SRCDIR/tar/bsdtar.1" "$DESTDIR/usr/share/man/man1/tar.1"
    ln -s tar.1 "$DESTDIR/usr/share/man/man1/bsdtar.1"
}

jinx_check() {
    jinx_check_program "$DESTDIR/usr/bin/tar" || return 1

    # Each compression there and back, with no other program on the path.
    local tar=("$QEMU" -L "$SYSROOT" "$DESTDIR/usr/bin/tar") pack out
    for pack in gzip xz zstd; do
        "${tar[@]}" -cf "packed.$pack" "--$pack" -C "$RECIPE_DIR" recipe.sh || return 1
        out="$(PATH=/nonexistent "$(command -v "$QEMU")" "${tar[@]:1}" -tf "packed.$pack")"
        [ "$out" = 'recipe.sh' ] || { echo "libarchive: $pack: expected recipe.sh, got '$out'" >&2; return 1; }
    done
}
