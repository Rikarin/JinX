# shellcheck shell=bash
# jinx-print-pages — makes the pages of a text that an application prints, a PDF file,
# from src/PrintPages. The application starts it, closed in as that is.
#
# The PDF library goes by an Anbu of its own, which is beside it for that reason.

RECIPE_SOURCE=""
RECIPE_EXTRA_SOURCES="pdf anbu-pdf"
RECIPE_SABLE="PrintPages Services DBus"
RECIPE_DEPENDS="glibc-runtime llvm-runtime jinx-libraries inter jetbrains-mono dejavu-fonts noto-fonts"

jinx_build() {
    jinx_sable_packages pdf=https://github.com/SableLang/PDF \
                        anbu-pdf=https://github.com/SableLang/Anbu
    jinx_sable_build PrintPages jinx-print-pages
    install -d "$DESTDIR/usr/lib/jinx"
    mv "$DESTDIR/usr/bin/jinx-print-pages" "$DESTDIR/usr/lib/jinx/"
}

jinx_check() {
    local said program="$DESTDIR/usr/lib/jinx/jinx-print-pages"
    jinx_check_program "$program"

    QEMU_SET_ENV="LD_LIBRARY_PATH=$DESTDIR/usr/lib" "$QEMU" -L "$SYSROOT" "$program" > "$BUILDDIR/notes.pdf" \
        <<< '{"title": "Notes", "page": ["21000", "29700", "2000"], "size": "11", "paragraphs": [[["b", "Notes"]]]}' || return 1
    said="$(head -c 8 "$BUILDDIR/notes.pdf")"
    [ "$said" = %PDF-1.7 ] || { echo "jinx-print-pages: makes no PDF file: $said" >&2; return 1; }
}
