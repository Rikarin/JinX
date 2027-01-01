# shellcheck shell=bash
# jinx-hello — the smallest Anbu application, from src/Hello: a window with a
# button and a text box, which the graphics check types and clicks into.

RECIPE_SOURCE=""
RECIPE_EXTRA_SOURCES="anbu platform"
RECIPE_SABLE="Hello JinX Theme Services DBus BundleTool Bundle"
# Platform opens the libraries it needs as it runs. The font is the one it
# looks for.
RECIPE_DEPENDS="glibc-runtime llvm-runtime jinx-libraries wayland libxkbcommon dbus jinx-bundle inter jetbrains-mono dejavu-fonts noto-fonts"

jinx_build() {
    jinx_sable_packages anbu=https://github.com/SableLang/Anbu \
                        platform=https://github.com/SableLang/Platform
    jinx_sable_application Hello jinx-hello
}

jinx_check() {
    jinx_check_application "$DESTDIR/usr/lib/jinx/applications/Hello.app/Contents/Bin/hello" io.jinx.Hello
}
