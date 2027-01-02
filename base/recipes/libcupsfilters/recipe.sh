# shellcheck shell=bash
# What the filters of CUPS do, as a library: a PDF file as the printer takes it.
#
# 2.1 and not 2.2, which reads PDF files in another way and of which its own authors say
# that it has major regressions.

RECIPE_SOURCE="libcupsfilters"
RECIPE_DEPENDS="glibc-runtime llvm-runtime cups qpdf poppler lcms2 fontconfig freetype zlib"

jinx_build() {
    jinx_freeze_autotools "$SRCDIR"
    # Only PDF files are printed: the dialog makes them of everything else, pictures and
    # texts included.
    "$SRCDIR/configure" \
        --host="$TARGET_TRIPLE" \
        --prefix=/usr \
        --libdir=/usr/lib \
        --sysconfdir=/etc \
        --localstatedir=/var \
        --disable-static \
        --disable-nls \
        --disable-imagefilters \
        --disable-exif \
        --disable-texttopdf \
        --disable-dbus \
        --disable-ghostscript \
        --disable-mutool \
        --without-jpeg \
        --without-png \
        --without-tiff \
        --without-jpegxl \
        --with-cups-config="$SYSROOT/usr/bin/cups-config" \
        --with-cups-rundir=/run/cups \
        --with-ippfind-path=/usr/bin/ippfind

    make -j"$JOBS"
    make DESTDIR="$DESTDIR" install
    rm -rf "${DESTDIR:?}/usr/share/doc"
    rm -f "${DESTDIR:?}/usr/lib/libcupsfilters.la"
}

jinx_check() {
    local symbols
    symbols="$(llvm-nm -D "$DESTDIR/usr/lib/libcupsfilters.so.2")"
    [[ "$symbols" == *cfFilterPDFToRaster* && "$symbols" == *cfFilterPDFToPDF* ]] || { echo 'libcupsfilters: no PDF file becomes pictures' >&2; return 1; }
}
