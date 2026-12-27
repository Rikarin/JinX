# shellcheck shell=bash
# jinx-wl-demo — the client Phase 4 is proved with.
#
# See src/demo.c for what it does. Why it is JinX's own rather than a
# third-party application: the exit criterion has to be checked without a
# screen, over a serial console, unattended. A terminal emulator would prove
# more to a human watching, and nothing at all to a script — whereas a client
# that prints "configured 640x480" and "frames=10" is evidence a machine can
# evaluate, which is what the A/B update model needs everything to be.
#
# What keeps it honest is that it speaks only the protocol: libwayland plus
# xdg-shell generated from wayland-protocols' XML, with no knowledge of the
# compositor's implementation. Anbu applications are the answer to
# "does a real toolkit work"; this is the answer to "does the protocol".

RECIPE_SOURCE=""
RECIPE_DEPENDS="wayland wayland-protocols wayland-scanner jinx-protocols libxkbcommon"

jinx_build() {
    local protocol_dir jinx_protocols
    protocol_dir="$(pkg-config --variable=pkgdatadir wayland-protocols)"
    jinx_protocols="$(pkg-config --variable=pkgdatadir jinx-protocols)"
    local xdg_shell="$protocol_dir/stable/xdg-shell/xdg-shell.xml"
    [ -f "$xdg_shell" ] || { echo "jinx-wl-demo: no xdg-shell.xml at $xdg_shell" >&2; return 1; }

    # The same generator every other Wayland component in the image used. It
    # runs on the build machine and emits target-independent C.
    local generated=()
    wayland-scanner client-header "$xdg_shell" "$BUILDDIR/xdg-shell-client-protocol.h"
    wayland-scanner private-code  "$xdg_shell" "$BUILDDIR/xdg-shell-protocol.c"
    generated+=("$BUILDDIR/xdg-shell-protocol.c")

    # JinX's own extensions, from the same XML the compositor generates its
    # server side from — which is the point of shipping the protocol as a
    # package rather than as two copies.
    local protocol name
    for protocol in "$jinx_protocols"/*.xml; do
        name="$(basename "$protocol" .xml)"
        wayland-scanner client-header "$protocol" "$BUILDDIR/$name-client-protocol.h"
        wayland-scanner private-code  "$protocol" "$BUILDDIR/$name-protocol.c"
        generated+=("$BUILDDIR/$name-protocol.c")
    done

    local cflags=() ldflags=()
    mapfile -t cflags  < <(pkg-config --cflags wayland-client xkbcommon | tr ' ' '\n' | grep -v '^$')
    mapfile -t ldflags < <(pkg-config --libs   wayland-client | tr ' ' '\n' | grep -v '^$')

    # -Wno-missing-field-initializers: designated initializers for a struct
    # with two dozen fields are the point of designated initializers.
    "$CC" -O2 -std=c11 -Wall -Wextra -Werror -Wno-missing-field-initializers \
        -I"$BUILDDIR" \
        "${cflags[@]}" \
        -o "$BUILDDIR/jinx-wl-demo" \
        "$RECIPE_DIR/src/demo.c" \
        "${generated[@]}" \
        "${ldflags[@]}"

    install -d "$DESTDIR/usr/bin"
    install -m 755 "$BUILDDIR/jinx-wl-demo" "$DESTDIR/usr/bin/jinx-wl-demo"

    # Installed but not enabled — see the unit's own header.
    install -d "$DESTDIR/usr/lib/systemd/system"
    install -m 644 "$RECIPE_DIR/jinx-wl-demo.service" \
                   "$DESTDIR/usr/lib/systemd/system/jinx-wl-demo.service"
}

jinx_check() {
    local binary="$DESTDIR/usr/bin/jinx-wl-demo"
    [ -x "$binary" ] || { echo 'jinx-wl-demo: not built' >&2; return 1; }

    llvm-readelf --file-header "$binary" | grep -q "$(
        case "$JINX_ARCH" in
            arm64)  echo 'AArch64' ;;
            x86_64) echo 'X86-64'  ;;
        esac
    )" || { echo 'jinx-wl-demo: wrong machine type' >&2; return 1; }
}
