# shellcheck shell=bash
# OpenSSL — TLS and the crypto primitives underneath it.
#
# Nothing in the boot path needs this. Its consumers are the base components
# that link libcrypto. JinX's own programs do not have to: Sable's library has
# its own TLS, X.509 and signatures.

RECIPE_SOURCE="openssl"
RECIPE_DEPENDS="glibc-runtime"

jinx_build() {
    # OpenSSL predates autotools conventions and has its own target names.
    # Cross-compilation is driven by $CC, which already carries --target and
    # --sysroot, so no --cross-compile-prefix is needed.
    local ossl_target
    case "$JINX_ARCH" in
        arm64)  ossl_target='linux-aarch64' ;;
        x86_64) ossl_target='linux-x86_64'  ;;
    esac

    "$SRCDIR/Configure" "$ossl_target" \
        --prefix=/usr \
        --openssldir=/etc/ssl \
        --libdir=lib \
        shared \
        no-tests \
        no-docs \
        `# Protocols and ciphers nothing should still be speaking. Each one` \
        `# removed is code that cannot be reached by a downgrade attack.` \
        no-ssl3 \
        no-ssl3-method \
        no-weak-ssl-ciphers \
        no-comp \
        enable-ktls

    make -j"$JOBS"

    # install_sw is the libraries, headers and the openssl(1) tool;
    # install_ssldirs creates /etc/ssl and drops openssl.cnf. The full `install`
    # target additionally writes man pages that no-docs already declined.
    make DESTDIR="$DESTDIR" install_sw install_ssldirs

    # The engines/modules directory is where a FIPS provider would go; empty
    # here, and an empty directory in an immutable image is just noise.
    find "$DESTDIR/usr/lib" -type d -empty -delete
}

jinx_check() {
    local missing=''
    for required in usr/lib/libssl.so.3 usr/lib/libcrypto.so.3 usr/bin/openssl; do
        [ -e "$DESTDIR/$required" ] || missing="$missing $required"
    done
    [ -z "$missing" ] || { echo "openssl: missing$missing" >&2; return 1; }
}
