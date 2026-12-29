# shellcheck shell=bash
# jinx-activity-monitor — what the machine does and which application does it,
# from src/ActivityMonitor, over src/Readings.

RECIPE_SOURCE=""
RECIPE_EXTRA_SOURCES="anbu platform"
RECIPE_SABLE="ActivityMonitor Readings JinX Theme Services DBus"
# Platform opens the libraries it needs as it runs. The font is the one it
# looks for.
RECIPE_DEPENDS="glibc-runtime llvm-runtime jinx-libraries wayland libxkbcommon dbus jinx-open inter jetbrains-mono dejavu-fonts"

jinx_build() {
    jinx_sable_packages anbu=https://github.com/SableLang/Anbu \
                        platform=https://github.com/SableLang/Platform
    jinx_sable_application ActivityMonitor jinx-activity-monitor ActivityMonitor/io.jinx.ActivityMonitor.svg
    # Of the icons, which the program has in it.
    local symbols
    symbols="$(echo "$SABLE_HOME"/cache/git/checkouts/Anbu-*/*/src/Symbols)"
    install -D -m 644 -t "$DESTDIR/usr/share/licenses/material-design-icons" \
        "$symbols"/{MaterialDesignIcons,Apache-2.0}.LICENSE
}

jinx_check() {
    jinx_check_application "$DESTDIR/usr/lib/jinx/applications/Activity Monitor.app/Contents/Bin/activity-monitor" io.jinx.ActivityMonitor
}
