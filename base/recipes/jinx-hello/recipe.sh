# shellcheck shell=bash
# jinx-hello — the smallest Anbu application, from src/hello: a window with a
# button and a text box, which the graphics check types and clicks into.

RECIPE_SOURCE=""
RECIPE_EXTRA_SOURCES="anbu platform"
RECIPE_SABLE="hello app"
# Platform opens the libraries it needs as it runs. The font is the one it
# looks for.
RECIPE_DEPENDS="glibc-runtime llvm-runtime wayland libxkbcommon dbus jinx-open inter jetbrains-mono dejavu-fonts"

jinx_build() {
    jinx_sable_packages anbu=https://github.com/SableLang/Anbu \
                        platform=https://github.com/SableLang/Platform
    jinx_sable_application hello jinx-hello hello/io.jinx.Hello.svg
}

jinx_check() {
    jinx_check_application "$DESTDIR/usr/lib/jinx/applications/Hello.app/Contents/Bin/hello" io.jinx.Hello
}
