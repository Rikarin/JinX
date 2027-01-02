# shellcheck shell=bash
# jinx-text-edit — texts: plain ones, Markdown and RTF, from src/TextEdit.

RECIPE_SOURCE=""
RECIPE_EXTRA_SOURCES="anbu platform"
RECIPE_SABLE="TextEdit JinX Theme Services DBus"
# Platform opens the libraries it needs as it runs. The font is the one it
# looks for.
RECIPE_DEPENDS="glibc-runtime llvm-runtime jinx-libraries wayland libxkbcommon dbus jinx-bundle inter jetbrains-mono dejavu-fonts noto-fonts"

jinx_build() {
    jinx_sable_packages anbu=https://github.com/SableLang/Anbu \
                        platform=https://github.com/SableLang/Platform
    jinx_sable_application TextEdit jinx-text-edit
    # Of the icons, which the program has in it.
    local symbols
    symbols="$(echo "$SABLE_HOME"/cache/git/checkouts/Anbu-*/"$(jinx-fetch --version anbu)"/src/Symbols)"
    install -D -m 644 -t "$DESTDIR/usr/share/licenses/material-design-icons" \
        "$symbols"/{MaterialDesignIcons,Apache-2.0}.LICENSE
}

jinx_check() {
    jinx_check_application "$DESTDIR/usr/lib/jinx/applications/Text Edit.app/Contents/Bin/text-edit" io.jinx.TextEdit
}
