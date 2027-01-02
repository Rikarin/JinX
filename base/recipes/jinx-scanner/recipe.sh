# shellcheck shell=bash
# jinx-scanner — scans from the devices on the local network, without a driver, from
# src/Scanner.

RECIPE_SOURCE=""
RECIPE_EXTRA_SOURCES="anbu platform"
RECIPE_SABLE="Scanner Glance JinX Theme Services DBus"
# Platform opens the libraries it needs as it runs. The font is the one it
# looks for.
RECIPE_DEPENDS="glibc-runtime llvm-runtime jinx-libraries wayland libxkbcommon dbus jinx-bundle inter jetbrains-mono dejavu-fonts noto-fonts"

jinx_build() {
    jinx_sable_packages anbu=https://github.com/SableLang/Anbu \
                        platform=https://github.com/SableLang/Platform
    jinx_sable_application Scanner jinx-scanner
    # Of the icons, which the program has in it.
    local symbols
    symbols="$(echo "$SABLE_HOME"/cache/git/checkouts/Anbu-*/"$(jinx-fetch --version anbu)"/src/Symbols)"
    install -D -m 644 -t "$DESTDIR/usr/share/licenses/material-design-icons" \
        "$symbols"/{MaterialDesignIcons,Apache-2.0}.LICENSE
}

jinx_check() {
    jinx_check_application "$DESTDIR/usr/lib/jinx/applications/Scanner.app/Contents/Bin/scanner" io.jinx.Scanner
}
