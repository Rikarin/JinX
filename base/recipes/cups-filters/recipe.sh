# shellcheck shell=bash
# The filters of CUPS: what libcupsfilters does, as programs that CUPS starts.

RECIPE_SOURCE="cups-filters"
RECIPE_DEPENDS="glibc-runtime llvm-runtime cups libcupsfilters libppd"

jinx_build() {
    jinx_freeze_autotools "$SRCDIR"
    # No foomatic, which runs commands that a PPD file names.
    "$SRCDIR/configure" \
        --host="$TARGET_TRIPLE" \
        --prefix=/usr \
        --libdir=/usr/lib \
        --sysconfdir=/etc \
        --localstatedir=/var \
        --disable-static \
        --disable-nls \
        --disable-imagefilters \
        --disable-ghostscript \
        --disable-mutool \
        --disable-foomatic \
        --disable-driverless \
        --enable-poppler \
        --disable-universal-cups-filter \
        --enable-individual-cups-filters \
        --with-cups-config="$SYSROOT/usr/bin/cups-config" \
        --with-ippfind-path=/usr/bin/ippfind \
        --with-shell=/bin/sh

    make -j"$JOBS"
    make DESTDIR="$DESTDIR" install
    # Everything is printed as PDF, and a printer without a driver takes that or a picture.
    find "${DESTDIR:?}/usr/lib/cups/filter" -type f ! -name pdftopdf ! -name pdftoraster -delete
    rm -rf "${DESTDIR:?}/usr/share/cups/mime"
    install -D -m 644 -t "$DESTDIR/usr/share/cups/mime" "$RECIPE_DIR/jinx.convs" "$SRCDIR/mime/cupsfilters.types"
    rm -rf "${DESTDIR:?}/usr/share/doc" "${DESTDIR:?}/usr/share/man" "${DESTDIR:?}/usr/share/ppd" "${DESTDIR:?}/usr/share/cups/drv"
}

jinx_check() {
    local filter needed
    for filter in pdftopdf pdftoraster; do
        [ -x "$DESTDIR/usr/lib/cups/filter/$filter" ] || { echo "cups-filters: no $filter" >&2; return 1; }
        needed="$(llvm-readelf -d "$DESTDIR/usr/lib/cups/filter/$filter")"
        [[ "$needed" == *libcupsfilters* ]] || { echo "cups-filters: $filter does nothing" >&2; return 1; }
    done
}
