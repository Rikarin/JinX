# shellcheck shell=bash
# jinx-picker — the window in which files and folders are chosen, from
# src/Picker, for whatever asks the desktop portal.

RECIPE_SOURCE=""
RECIPE_EXTRA_SOURCES="anbu platform"
RECIPE_SABLE="Picker JinX Theme Folders Bundle Services DBus"
# Platform opens the libraries it needs as it runs.
RECIPE_DEPENDS="glibc-runtime llvm-runtime jinx-libraries wayland libxkbcommon dbus inter jetbrains-mono dejavu-fonts noto-fonts jinx-as-caller"

jinx_build() {
    jinx_sable_packages anbu=https://github.com/SableLang/Anbu \
                        platform=https://github.com/SableLang/Platform
    jinx_sable_build Picker jinx-picker
    # Of the icons, which the program has in it.
    local symbols
    symbols="$(echo "$SABLE_HOME"/cache/git/checkouts/Anbu-*/"$(jinx-fetch --version anbu)"/src/Symbols)"
    install -D -m 644 -t "$DESTDIR/usr/share/licenses/material-design-icons" \
        "$symbols"/{MaterialDesignIcons,Apache-2.0}.LICENSE
    # Enabled by the jinx-system recipe.
    install -d "$DESTDIR/usr/lib/systemd/system"
    install -m 644 "$RECIPE_DIR"/jinx-picker{.socket,@.service} \
                   "$DESTDIR/usr/lib/systemd/system/"
}

jinx_check() {
    # It does nothing without a question.
    jinx_check_application "$DESTDIR/usr/bin/jinx-picker" io.jinx.Picker <<< '{"kind": "file"}'
}
