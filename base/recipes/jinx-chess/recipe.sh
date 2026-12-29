# shellcheck shell=bash
# jinx-chess — chess, from src/Chess, over src/ChessEngine.

RECIPE_SOURCE=""
RECIPE_EXTRA_SOURCES="anbu platform"
RECIPE_SABLE="Chess ChessEngine JinX Theme Services DBus"
# Platform opens the libraries it needs as it runs. The font is the one it
# looks for.
RECIPE_DEPENDS="glibc-runtime llvm-runtime jinx-libraries wayland libxkbcommon dbus jinx-open inter jetbrains-mono dejavu-fonts"

jinx_build() {
    jinx_sable_packages anbu=https://github.com/SableLang/Anbu \
                        platform=https://github.com/SableLang/Platform
    jinx_sable_application Chess jinx-chess Chess/io.jinx.Chess.svg
}

jinx_check() {
    jinx_check_application "$DESTDIR/usr/lib/jinx/applications/Chess.app/Contents/Bin/chess" io.jinx.Chess
}
