# shellcheck shell=bash
# PCRE2: regular expressions, for GLib, which has no others.
#
# Without its compiler to machine code: who uses it may not make memory that is written
# and then run.

RECIPE_SOURCE="pcre2"
RECIPE_DEPENDS="glibc-runtime"

jinx_build() {
    "$SRCDIR/configure" \
        --host="$TARGET_TRIPLE" \
        --prefix=/usr \
        --disable-static \
        --enable-pcre2-8 \
        --disable-pcre2-16 \
        --disable-pcre2-32 \
        --enable-unicode \
        --disable-jit \
        --disable-pcre2grep-libz \
        --disable-pcre2grep-libbz2 \
        --disable-pcre2test-libedit \
        --disable-pcre2test-libreadline

    make -j"$JOBS"
    make DESTDIR="$DESTDIR" install
    rm -rf "$DESTDIR"/usr/lib/*.la "$DESTDIR/usr/share/doc" \
           "$DESTDIR/usr/bin/pcre2grep" "$DESTDIR/usr/bin/pcre2test" "$DESTDIR/usr/share/man/man1"
}

jinx_check() {
    [ -e "$DESTDIR/usr/lib/libpcre2-8.so.0" ] || { echo 'pcre2: libpcre2-8.so.0 missing' >&2; return 1; }
}
