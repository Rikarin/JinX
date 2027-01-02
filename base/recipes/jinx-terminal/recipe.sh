# shellcheck shell=bash
# jinx-terminal — the user's shell in tabs and panes, from src/Terminal.

RECIPE_SOURCE=""
RECIPE_EXTRA_SOURCES="anbu platform"
RECIPE_SABLE="Terminal JinX Theme Services DBus"
# Platform opens the libraries it needs as it runs. The font is the one it
# looks for. The shell and what describes the terminal to programs are the
# user's to run.
RECIPE_DEPENDS="glibc-runtime llvm-runtime jinx-libraries wayland libxkbcommon dbus jinx-bundle inter jetbrains-mono dejavu-fonts noto-fonts zsh ncurses"

jinx_build() {
    jinx_sable_packages anbu=https://github.com/SableLang/Anbu \
                        platform=https://github.com/SableLang/Platform
    jinx_sable_application Terminal jinx-terminal
    # Of the icons, which the program has in it.
    local symbols
    symbols="$(echo "$SABLE_HOME"/cache/git/checkouts/Anbu-*/"$(jinx-fetch --version anbu)"/src/Symbols)"
    install -D -m 644 -t "$DESTDIR/usr/share/licenses/material-design-icons" \
        "$symbols"/{MaterialDesignIcons,Apache-2.0}.LICENSE
}

jinx_check() {
    jinx_check_application "$DESTDIR/usr/lib/jinx/applications/Terminal.app/Contents/Bin/terminal" io.jinx.Terminal
}
