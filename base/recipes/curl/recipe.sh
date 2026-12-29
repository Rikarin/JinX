# shellcheck shell=bash
# curl: HTTP and FTP from the command line, over the image's OpenSSL.

RECIPE_SOURCE="curl"
RECIPE_DEPENDS="glibc-runtime openssl ca-certificates zlib zstd"

CURL_CA_BUNDLE_PATH=/etc/ssl/certs/ca-certificates.crt

jinx_build() {
    # A static library: only the program uses it. JinX's own programs have the
    # HTTP client of Sable's library.
    CFLAGS=-O2 LDFLAGS=-s "$SRCDIR/configure" \
        --host="$TARGET_TRIPLE" \
        --prefix=/usr \
        --disable-shared \
        --enable-static \
        --with-openssl \
        `# The one from ca-certificates. In a cross build configure does not` \
        `# look for one, and curl would then trust nobody.` \
        --with-ca-bundle="$CURL_CA_BUNDLE_PATH" \
        --without-ca-path \
        --with-zlib \
        --with-zstd \
        --enable-ipv6 \
        --enable-threaded-resolver \
        `# Libraries that the image does not have. Without nghttp2 it speaks` \
        `# HTTP/1.1, which every server does.` \
        --disable-ares \
        --without-brotli \
        --without-nghttp2 \
        --without-nghttp3 \
        --without-ngtcp2 \
        --without-quiche \
        --without-libpsl \
        --without-libidn2 \
        --without-libssh2 \
        --without-libssh \
        --without-libgsasl \
        --without-libuv \
        --without-gssapi \
        --disable-ldap \
        --disable-ldaps \
        `# Protocols that nobody uses it for here.` \
        --disable-dict \
        --disable-gopher \
        --disable-imap \
        --disable-ipfs \
        --disable-mqtt \
        --disable-pop3 \
        --disable-rtsp \
        --disable-smtp \
        --disable-telnet \
        --disable-tftp \
        `# The manual is the page, without a second copy in the program. zsh` \
        `# has a completion of its own for curl.` \
        --disable-manual \
        --enable-docs \
        --without-zsh-functions-dir \
        --without-fish-functions-dir

    make -j"$JOBS" -C lib
    make -j"$JOBS" -C src
    make -C docs/cmdline-opts curl.1

    install -D -m755 src/curl "$DESTDIR/usr/bin/curl"
    install -D -m644 docs/cmdline-opts/curl.1 "$DESTDIR/usr/share/man/man1/curl.1"
}

jinx_check() {
    jinx_check_program "$DESTDIR/usr/bin/curl" || return 1

    # That it was built with the bundle, and that the bundle is there.
    grep -qaF "$CURL_CA_BUNDLE_PATH" "$DESTDIR/usr/bin/curl" && [ -s "$SYSROOT$CURL_CA_BUNDLE_PATH" ] \
        || { echo 'curl: no CA bundle, so it would refuse every server' >&2; return 1; }

    local out
    out="$("$QEMU" -L "$SYSROOT" "$DESTDIR/usr/bin/curl" --version)"
    [[ "$out" == *OpenSSL/* && "$out" == *' https '* ]] \
        || { echo "curl: no TLS: $out" >&2; return 1; }
}
