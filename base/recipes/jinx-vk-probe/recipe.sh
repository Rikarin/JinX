# shellcheck shell=bash
# jinx-vk-probe — the Vulkan runtime, as something a script can check.
#
# See src/probe.c for what it does and why the frame is a clear rather than a
# triangle. This recipe exists for the same reason jinx-wl-demo's does: the
# graphics stack has to be provable over a serial console, unattended, before
# there is a toolkit on top of it to prove it by accident.
#
# The difference between the two is the whole of Phase 5's graphics work.
# jinx-wl-demo answers "does the protocol work" with wl_shm buffers it fills
# itself. This answers "does Vulkan work" — loader, ICD, device, swapchain,
# present — which is the question an Anbu application's first frame asks.

# Not built unless asked for, with scripts/build.sh --with-lavapipe.
RECIPE_OPTIONAL=1
RECIPE_SOURCE=""
RECIPE_DEPENDS="wayland wayland-protocols wayland-scanner vulkan-headers vulkan-loader lavapipe"

jinx_build() {
    local protocol_dir xdg_shell
    protocol_dir="$(pkg-config --variable=pkgdatadir wayland-protocols)"
    xdg_shell="$protocol_dir/stable/xdg-shell/xdg-shell.xml"
    [ -f "$xdg_shell" ] || { echo "jinx-vk-probe: no xdg-shell.xml at $xdg_shell" >&2; return 1; }

    wayland-scanner client-header "$xdg_shell" "$BUILDDIR/xdg-shell-client-protocol.h"
    wayland-scanner private-code  "$xdg_shell" "$BUILDDIR/xdg-shell-protocol.c"

    # ⚠ No jinx-shell-v1 and no jinx-menu-v1, deliberately. A probe that
    # bound JinX's own extensions would stop being a check of the *Vulkan*
    # stack and start being a second copy of jinx-wl-demo. What it presents
    # is an undecorated xdg_toplevel, which the contract says must work.
    local cflags=() ldflags=()
    mapfile -t cflags  < <(pkg-config --cflags wayland-client vulkan | tr ' ' '\n' | grep -v '^$')
    mapfile -t ldflags < <(pkg-config --libs   wayland-client vulkan | tr ' ' '\n' | grep -v '^$')

    "$CC" -O2 -std=c11 -Wall -Wextra -Werror -Wno-missing-field-initializers \
        -I"$BUILDDIR" \
        "${cflags[@]}" \
        -o "$BUILDDIR/jinx-vk-probe" \
        "$RECIPE_DIR/src/probe.c" \
        "$BUILDDIR/xdg-shell-protocol.c" \
        "${ldflags[@]}"

    install -d "$DESTDIR/usr/bin"
    install -m 755 "$BUILDDIR/jinx-vk-probe" "$DESTDIR/usr/bin/jinx-vk-probe"

    install -d "$DESTDIR/usr/lib/systemd/system"
    install -m 644 "$RECIPE_DIR/jinx-vk-probe.service" \
                   "$DESTDIR/usr/lib/systemd/system/jinx-vk-probe.service"
}

jinx_check() {
    local binary="$DESTDIR/usr/bin/jinx-vk-probe"
    [ -x "$binary" ] || { echo 'jinx-vk-probe: not built' >&2; return 1; }

    local want
    case "$JINX_ARCH" in
        arm64)  want='AArch64' ;;
        x86_64) want='X86-64'  ;;
    esac
    llvm-readelf --file-header "$binary" | grep -q "$want" \
        || { echo 'jinx-vk-probe: wrong machine type' >&2; return 1; }

    # It must reach Vulkan through the loader rather than through a driver it
    # linked directly — that is the whole architecture, and linking libvulkan
    # is what proves the probe is testing the same path an application takes.
    llvm-readelf --dynamic "$binary" | grep -q 'libvulkan' \
        || { echo 'jinx-vk-probe: does not link libvulkan' >&2; return 1; }
}
