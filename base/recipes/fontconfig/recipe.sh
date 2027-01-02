# shellcheck shell=bash
# Fontconfig: which font stands for one that a PDF file names and does not bring, for
# Poppler. Ours find fonts in Sable.

RECIPE_SOURCE="fontconfig"
RECIPE_DEPENDS="glibc-runtime expat freetype"

jinx_build() {
    meson setup "$BUILDDIR" "$SRCDIR" \
        --cross-file "$MESON_CROSS" \
        --prefix=/usr \
        --libdir=lib \
        --sysconfdir=/etc \
        --localstatedir=/var \
        --buildtype=release \
        -Dxml-backend=expat \
        -Ddoc=disabled \
        -Dnls=disabled \
        -Dtests=disabled \
        -Dtools=enabled \
        -Dcache-build=disabled \
        -Diconv=disabled \
        -Ddefault-fonts-dirs=/usr/share/fonts

    meson compile -C "$BUILDDIR" -j "$JOBS"
    DESTDIR="$DESTDIR" meson install -C "$BUILDDIR" --no-rebuild
    # Of its programs only the one that says which font it is.
    find "$DESTDIR/usr/bin" -type f ! -name fc-match -delete
    install -D -m 644 "$RECIPE_DIR/50-jinx.conf" "$DESTDIR/etc/fonts/conf.d/50-jinx.conf"
}

jinx_check() {
    [ -e "$DESTDIR/usr/lib/libfontconfig.so.1" ] && [ -e "$DESTDIR/etc/fonts/fonts.conf" ] \
        || { echo 'fontconfig: its library or its configuration is missing' >&2; return 1; }
}
