# shellcheck shell=bash
# jinx-open-dialog — the window in which `open` asks about an application's first
# start, and says why one does not start, from src/OpenDialog.

RECIPE_SOURCE=""
RECIPE_EXTRA_SOURCES="anbu platform"
RECIPE_SABLE="OpenDialog Bundle JinX Theme Services DBus"
# Platform opens the libraries it needs as it runs.
RECIPE_DEPENDS="glibc-runtime llvm-runtime jinx-libraries wayland libxkbcommon dbus inter jetbrains-mono dejavu-fonts noto-fonts"

jinx_build() {
    jinx_sable_packages anbu=https://github.com/SableLang/Anbu \
                        platform=https://github.com/SableLang/Platform
    jinx_sable_build OpenDialog jinx-open-dialog
    # Nobody types its name: `open` starts it.
    install -d "$DESTDIR/usr/lib/jinx"
    mv "$DESTDIR/usr/bin/jinx-open-dialog" "$DESTDIR/usr/lib/jinx/"
    # Of the icons, which the program has in it.
    local symbols
    symbols="$(echo "$SABLE_HOME"/cache/git/checkouts/Anbu-*/"$(jinx-fetch --version anbu)"/src/Symbols)"
    install -D -m 644 -t "$DESTDIR/usr/share/licenses/material-design-icons" \
        "$symbols"/{MaterialDesignIcons,Apache-2.0}.LICENSE
}

jinx_check() {
    # It does nothing without a question.
    jinx_check_application "$DESTDIR/usr/lib/jinx/jinx-open-dialog" io.jinx.Open \
        <<< '{"kind": "refused", "application": "Notes", "detail": "it is not signed"}'
}
