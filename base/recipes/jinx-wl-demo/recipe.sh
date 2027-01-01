# shellcheck shell=bash
# jinx-wl-demo — a client that says what the compositor did for it, from
# src/WaylandDemo.
#
# The graphics check has no screen to look at: it goes by the lines this prints.
# It writes its messages itself, with no toolkit or libwayland between, so what it
# proves is the protocol and nothing else.

RECIPE_SOURCE=""
RECIPE_SABLE="WaylandDemo ProtocolScanner Wire"
RECIPE_DEPENDS="glibc-runtime llvm-runtime jinx-libraries jinx-protocols"

jinx_build() {
    WaylandDemo/generate.sh "$(pkg-config --variable=pkgdatadir jinx-protocols)"
    jinx_sable_build WaylandDemo jinx-wl-demo

    # Installed but not enabled: see the unit.
    install -D -m 644 "$RECIPE_DIR/jinx-wl-demo.service" \
                      "$DESTDIR/usr/lib/systemd/system/jinx-wl-demo.service"
}

jinx_check() {
    local binary="$DESTDIR/usr/bin/jinx-wl-demo" said
    jinx_check_program "$binary" || return 1

    # It runs, up to where it finds no compositor.
    said="$(env -u WAYLAND_DISPLAY XDG_RUNTIME_DIR=/nonexistent "$QEMU" -L "$SYSROOT" "$binary" 2>&1 || true)"
    [[ "$said" == *JINX-WL-DEMO-FAILED* ]] \
        || { echo "jinx-wl-demo: does not start: $said" >&2; return 1; }
}
