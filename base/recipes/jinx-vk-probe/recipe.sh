# shellcheck shell=bash
# jinx-vk-probe — whether Vulkan works, as something a script can check, from
# src/VulkanProbe.
#
# The other half of jinx-wl-demo: that one fills its pictures itself, this one goes
# by the loader, its driver, a device and a swapchain, as the first picture of an
# application does, through the same packages.

# Not built unless asked for, with scripts/build.sh --with-lavapipe.
RECIPE_OPTIONAL=1
RECIPE_SOURCE=""
RECIPE_EXTRA_SOURCES="platform"
RECIPE_SABLE="VulkanProbe"
# Platform opens the libraries it needs as it runs.
RECIPE_DEPENDS="glibc-runtime llvm-runtime jinx-libraries wayland libxkbcommon vulkan-loader lavapipe"

jinx_build() {
    jinx_sable_packages platform=https://github.com/SableLang/Platform
    jinx_sable_build VulkanProbe jinx-vk-probe

    install -D -m 644 "$RECIPE_DIR/jinx-vk-probe.service" \
                      "$DESTDIR/usr/lib/systemd/system/jinx-vk-probe.service"
}

jinx_check() {
    local binary="$DESTDIR/usr/bin/jinx-vk-probe" said
    jinx_check_program "$binary" || return 1

    # It runs, up to where it finds no compositor.
    said="$(env -u WAYLAND_DISPLAY XDG_RUNTIME_DIR=/nonexistent "$QEMU" -L "$SYSROOT" "$binary" 2>&1 || true)"
    [[ "$said" == *JINX-VK-PROBE-FAILED* ]] \
        || { echo "jinx-vk-probe: does not start: $said" >&2; return 1; }
}
