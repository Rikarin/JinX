# shellcheck shell=bash
# Little CMS: the colors of a PDF file as the printer has them, for Poppler and the
# filters of CUPS.

RECIPE_SOURCE="lcms2"
RECIPE_DEPENDS="glibc-runtime"

jinx_build() {
    # The two plugins are under the GPL's third version, and make nothing here faster
    # that is slow.
    meson setup "$BUILDDIR" "$SRCDIR" \
        --cross-file "$MESON_CROSS" \
        --prefix=/usr \
        --libdir=lib \
        --buildtype=release \
        -Djpeg=disabled \
        -Dtiff=disabled \
        -Dutils=false \
        -Dfastfloat=false \
        -Dthreaded=false \
        -Dtests=disabled

    meson compile -C "$BUILDDIR" -j "$JOBS"
    DESTDIR="$DESTDIR" meson install -C "$BUILDDIR" --no-rebuild
}

jinx_check() {
    [ -e "$DESTDIR/usr/lib/liblcms2.so.2" ] || { echo 'lcms2: liblcms2.so.2 missing' >&2; return 1; }
}
