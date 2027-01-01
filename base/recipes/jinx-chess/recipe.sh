# shellcheck shell=bash
# jinx-chess — chess, from src/Chess, over src/ChessEngine, and what its files look like,
# from src/ChessPreview.

RECIPE_SOURCE=""
RECIPE_EXTRA_SOURCES="anbu platform"
RECIPE_SABLE="Chess ChessPreview ChessEngine Glance JinX Theme Services DBus"
# Platform opens the libraries it needs as it runs. The font is the one it
# looks for.
RECIPE_DEPENDS="glibc-runtime llvm-runtime jinx-libraries wayland libxkbcommon dbus jinx-bundle inter jetbrains-mono dejavu-fonts noto-fonts"

jinx_build() {
    jinx_sable_packages anbu=https://github.com/SableLang/Anbu \
                        platform=https://github.com/SableLang/Platform
    jinx_sable_application Chess jinx-chess jinx-chess-preview
}

jinx_check() {
    jinx_check_application "$DESTDIR/usr/lib/jinx/applications/Chess.app/Contents/Bin/chess" io.jinx.Chess || return 1
    jinx_check_program "$DESTDIR/usr/lib/jinx/applications/Chess.app/Contents/Bin/chess-preview"
}
