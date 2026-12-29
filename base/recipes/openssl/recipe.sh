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
        `# Protocols and ciphers nothing should still be speaking. Each one` \
        `# removed is code that cannot be reached by a downgrade attack.` \
        no-ssl3 \
        no-ssl3-method \
        no-weak-ssl-ciphers \
        no-comp \
        enable-ktls

    # Not `make` alone, which would format every page there is.
    make -j"$JOBS" build_sw

    # install_sw is the libraries, headers and the openssl(1) tool;
    # install_ssldirs creates /etc/ssl and drops openssl.cnf.
    make DESTDIR="$DESTDIR" install_sw install_ssldirs

    # Of the manual, what is about that tool and its files: the library's pages
    # are some thousands, and the HTML is the same once more.
    make DESTDIR="$DESTDIR" install_man_docs MANDOCS3= MANDOCS7= MANSUFFIX=
    # `openssl passwd` is openssl-passwd(1). Its second name, passwd(1), is that of
    # another program, and so with the others; openssl-cmds has all those names.
    find "$DESTDIR/usr/share/man/man1" -type l ! -name 'openssl-*' -delete
    rm "$DESTDIR/usr/share/man/man1/openssl-cmds.1"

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
    [ -s "$DESTDIR/usr/share/man/man1/openssl-passwd.1" ] \
        || { echo 'openssl: no manual page openssl-passwd.1' >&2; return 1; }
    [ ! -e "$DESTDIR/usr/share/man/man1/passwd.1" ] \
        || { echo "openssl: its passwd.1 would hide shadow's" >&2; return 1; }
}
