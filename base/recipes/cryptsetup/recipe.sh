# shellcheck shell=bash
# cryptsetup — LUKS2 for what is encrypted, and dm-verity for what must not
# change. systemd unlocks with its library; the programs make and repair volumes.

RECIPE_SOURCE="cryptsetup"
RECIPE_DEPENDS="glibc-runtime openssl util-linux libdevmapper json-c popt"

jinx_build() {
    "$SRCDIR/configure" \
        --host="$TARGET_TRIPLE" \
        --prefix=/usr \
        --libdir=/usr/lib \
        --sbindir=/usr/bin \
        --disable-static \
        --disable-nls \
        --disable-selinux \
        `# OpenSSL has Argon2 of its own.` \
        --with-crypto_backend=openssl \
        --disable-internal-argon2 \
        --enable-cryptsetup \
        --enable-veritysetup \
        --disable-integritysetup \
        --disable-ssh-token \
        `# systemd's own unlock with a TPM and with a FIDO2 key.` \
        --enable-external-tokens \
        --disable-asciidoc \
        --with-tmpfilesdir=/usr/lib/tmpfiles.d

    make -j"$JOBS"
    make DESTDIR="$DESTDIR" install
    rm -f "$DESTDIR"/usr/lib/*.la
}

jinx_check() {
    local said
    [ -e "$DESTDIR/usr/lib/libcryptsetup.so.12" ] || { echo 'cryptsetup: libcryptsetup.so.12 missing' >&2; return 1; }

    # Argon2 is what makes guessing a password expensive, and is found only as
    # it runs where the backend has it.
    said="$(QEMU_SET_ENV="LD_LIBRARY_PATH=$DESTDIR/usr/lib" "$QEMU" -L "$SYSROOT" "$DESTDIR/usr/bin/cryptsetup" --help)"
    [[ "$said" == *'argon2id'* ]] || { echo "cryptsetup: does not make volumes with Argon2: $said" >&2; return 1; }
}
