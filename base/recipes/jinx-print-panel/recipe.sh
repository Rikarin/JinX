# shellcheck shell=bash
# jinx-print-panel — the window in which the user says how something is printed, or saves
# it as a PDF file, from src/PrintPanel, for whatever asks the desktop portal.

RECIPE_SOURCE=""
RECIPE_EXTRA_SOURCES="anbu platform"
RECIPE_SABLE="PrintPanel JinX Theme Services DBus"
# Platform opens the libraries it needs as it runs.
RECIPE_DEPENDS="glibc-runtime llvm-runtime jinx-libraries wayland libxkbcommon dbus inter jetbrains-mono dejavu-fonts noto-fonts jinx-as-caller jinx-printing"

jinx_build() {
    jinx_sable_packages anbu=https://github.com/SableLang/Anbu \
                        platform=https://github.com/SableLang/Platform
    jinx_sable_build PrintPanel jinx-print-panel
    # Nobody types its name: its socket starts it.
    install -d "$DESTDIR/usr/lib/jinx"
    mv "$DESTDIR/usr/bin/jinx-print-panel" "$DESTDIR/usr/lib/jinx/"
    # Of the icons, which the program has in it.
    local symbols
    symbols="$(echo "$SABLE_HOME"/cache/git/checkouts/Anbu-*/"$(jinx-fetch --version anbu)"/src/Symbols)"
    install -D -m 644 -t "$DESTDIR/usr/share/licenses/material-design-icons" \
        "$symbols"/{MaterialDesignIcons,Apache-2.0}.LICENSE
    # Enabled by the jinx-system recipe.
    install -D -m 644 -t "$DESTDIR/usr/lib/systemd/system" \
        "$RECIPE_DIR"/jinx-print-panel{.socket,@.service}
}

jinx_check() {
    # It does nothing without a question.
    jinx_check_application "$DESTDIR/usr/lib/jinx/jinx-print-panel" io.jinx.Print <<< '{"title": "Notes"}'
}
