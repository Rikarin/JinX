# shellcheck shell=bash
# wlroots — the parts of a Wayland compositor that are not policy.
#
# Modesetting, buffer allocation, input device handling, and correct
# implementations of two dozen protocols. The compositor drives all of it
# and owns every decision above it: where windows go, what has focus, what the
# keybindings do. That split is the reason wlroots is here at all — the
# protocol wire format is easy to write, and DRM/KMS is years of work.
#
# It draws with GLES 2, on buffers from gbm, both from base/recipes/mesa, or with
# pixman on the processor, into DRM dumb buffers. Which of the two, the compositor
# says (src/Compositor, Compositor+Renderer.sb). Not with Vulkan: what the
# compositor draws itself, in the middle of what wlroots draws, can only be put
# into GLES, which draws at once.

RECIPE_SOURCE="wlroots"
RECIPE_DEPENDS="glibc-runtime wayland wayland-protocols libdrm mesa pixman \
                libxkbcommon libinput libdisplay-info hwdata seatd systemd"

jinx_build() {
    meson setup "$BUILDDIR" "$SRCDIR" \
        --cross-file "$MESON_CROSS" \
        --native-file "$MESON_NATIVE" \
        --prefix=/usr \
        --buildtype=release \
        `# wlroots compiles itself with -Werror. JinX builds it with a clang` \
        `# several major versions newer than the one this release was tested` \
        `# against, which is the same situation the kernel recipe is in and` \
        `# gets the same answer.` \
        -Dwerror=false \
        \
        `# See the header. Pixman and dumb buffers are always in.` \
        -Drenderers=gles2 \
        -Dallocators=gbm \
        \
        `# drm gives real modesetting; libinput gives real keyboards. The x11` \
        `# backend nests inside an X server, of which JinX has none.` \
        -Dbackends=drm,libinput \
        -Dsession=enabled \
        \
        -Dxwayland=disabled \
        -Dexamples=false \
        `# Color management is lcms2, and the compositor has no color policy` \
        `# to apply yet.` \
        -Dcolor-management=disabled \
        `# libliftoff offloads composition onto hardware planes, where` \
        `# neither glass nor round corners could be.` \
        -Dlibliftoff=disabled \
        -Dxcb-errors=disabled

    meson compile -C "$BUILDDIR" -j "$JOBS"
    DESTDIR="$DESTDIR" meson install -C "$BUILDDIR" --no-rebuild
}

jinx_check() {
    local lib="$DESTDIR/usr/lib/libwlroots-0.19.so"
    [ -e "$lib" ] || { echo 'wlroots: libwlroots-0.19.so missing' >&2; return 1; }

    # The configuration above is load-bearing and silently degradable: meson
    # would happily build a wlroots with no DRM backend if libdisplay-info or
    # hwdata went missing, and the failure would surface as "no outputs found"
    # inside a VM at the end of a twenty-minute build.
    local symbols missing=''
    symbols="$(llvm-nm --defined-only --dynamic "$lib" | awk '{ print $NF }')"
    for symbol in wlr_drm_backend_create wlr_libinput_backend_create \
                  wlr_pixman_renderer_create wlr_drm_dumb_allocator_create \
                  wlr_gles2_renderer_create_with_drm_fd wlr_gbm_allocator_create \
                  wlr_session_create wlr_xdg_shell_create wlr_scene_create; do
        grep -qx "$symbol" <<<"$symbols" || missing="$missing $symbol"
    done
    if [ -n "$missing" ]; then
        echo "wlroots: built without$missing — check the meson options above" >&2
        echo 'wlroots: nearby symbols that were exported:' >&2
        grep -E 'session|backend_create|allocator_create' <<<"$symbols" | sed 's/^/  /' >&2
        return 1
    fi
}
