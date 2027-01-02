# shellcheck shell=bash
# FreeType: the letters of a PDF file as it is printed, for Poppler. Ours are drawn in
# Sable.

RECIPE_SOURCE="freetype"
RECIPE_DEPENDS="glibc-runtime zlib"

jinx_build() {
    meson setup "$BUILDDIR" "$SRCDIR" \
        --cross-file "$MESON_CROSS" \
        --prefix=/usr \
        --libdir=lib \
        --buildtype=release \
        -Dzlib=system \
        -Dmmap=enabled \
        -Dbrotli=disabled \
        -Dbzip2=disabled \
        -Dharfbuzz=disabled \
        -Dpng=disabled \
        -Dtests=disabled

    meson compile -C "$BUILDDIR" -j "$JOBS"
    DESTDIR="$DESTDIR" meson install -C "$BUILDDIR" --no-rebuild
}

jinx_check() {
    [ -e "$DESTDIR/usr/lib/libfreetype.so.6" ] || { echo 'freetype: libfreetype.so.6 missing' >&2; return 1; }
}
