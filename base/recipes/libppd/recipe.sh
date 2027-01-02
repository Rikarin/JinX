# shellcheck shell=bash
# PPD files, in which CUPS 2 writes down what a printer can do, also of one without a
# driver. The filters read them there.

RECIPE_SOURCE="libppd"
RECIPE_DEPENDS="glibc-runtime llvm-runtime cups libcupsfilters zlib"

jinx_build() {
    jinx_freeze_autotools "$SRCDIR"
    # Without what makes PostScript: no printer without a driver wants it. It does not
    # compile without any, so it believes in a pdftops, which poppler does not install.
    "$SRCDIR/configure" \
        --host="$TARGET_TRIPLE" \
        --prefix=/usr \
        --libdir=/usr/lib \
        --sysconfdir=/etc \
        --localstatedir=/var \
        --disable-static \
        --disable-nls \
        --disable-ghostscript \
        --with-pdftops=pdftops \
        --with-pdftops-path=/usr/bin/pdftops \
        --disable-gs-ps2write \
        --disable-mutool \
        --disable-pdftocairo \
        --disable-acroread \
        --with-cups-config="$SYSROOT/usr/bin/cups-config" \
        --with-cups-rundir=/run/cups \
        --with-ippfind-path=/usr/bin/ippfind

    make -j"$JOBS"
    make DESTDIR="$DESTDIR" install
    rm -rf "${DESTDIR:?}/usr/share/doc" "${DESTDIR:?}/usr/share/ppdc"
    rm -f "${DESTDIR:?}/usr/lib/libppd.la"
}

jinx_check() {
    [ -e "$DESTDIR/usr/lib/libppd.so.2" ] || { echo 'libppd: libppd.so.2 missing' >&2; return 1; }
}
