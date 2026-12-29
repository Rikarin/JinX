# shellcheck shell=bash
# tpm2-tss — how a program speaks to the machine's TPM. systemd seals the key of
# a volume with it, so that only this machine, started as it was, has the key.
#
# Of its layers the lower three are built: FAPI, the highest, wants curl and a
# folder it can write to, and nothing here speaks to it.

RECIPE_SOURCE="tpm2-tss"
RECIPE_DEPENDS="glibc-runtime openssl"

jinx_build() {
    # Its accounts and folders are those of a daemon that is not here: the
    # kernel's resource manager, /dev/tpmrm0, does that work.
    "$SRCDIR/configure" \
        --host="$TARGET_TRIPLE" \
        --prefix=/usr \
        --libdir=/usr/lib \
        --disable-static \
        --disable-fapi \
        --disable-policy \
        --disable-doxygen-doc \
        --disable-tcti-mssim \
        --disable-tcti-swtpm \
        --disable-tcti-pcap \
        --disable-tcti-libtpms \
        --disable-tcti-cmd \
        --disable-tcti-spi-helper \
        --disable-tcti-i2c-helper \
        --with-crypto=ossl \
        --without-udevrulesdir \
        --without-sysusersdir \
        --without-tmpfilesdir

    make -j"$JOBS"
    make DESTDIR="$DESTDIR" install
    rm -f "$DESTDIR"/usr/lib/*.la
}

jinx_check() {
    local missing=''
    for required in libtss2-esys.so.0 libtss2-mu.so.0 libtss2-rc.so.0 libtss2-tcti-device.so.0; do
        [ -e "$DESTDIR/usr/lib/$required" ] || missing="$missing $required"
    done
    [ -z "$missing" ] || { echo "tpm2-tss: missing$missing" >&2; return 1; }
}
