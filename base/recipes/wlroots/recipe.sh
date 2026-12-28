# shellcheck shell=bash
# wlroots — the parts of a Wayland compositor that are not policy.
#
# Modesetting, buffer allocation, input device handling, and correct
# implementations of two dozen protocols. The compositor drives all of it
# and owns every decision above it: where windows go, what has focus, what the
# keybindings do. That split is the reason wlroots is here at all — the
# protocol wire format is easy to write, and DRM/KMS is years of work.
#
# ---------------------------------------------------------------------------
# There is no GL in this build, and that is a decision rather than an omission.
# ---------------------------------------------------------------------------
#
# wlroots' usual renderer is GLES2 through EGL, and its usual allocator is gbm.
# Both come from Mesa, and both need a DRM *render* node — a second device node
# that accepts GPU command submission. QEMU's virtio-gpu exposes one only when
# the host runs virglrenderer with a working GL context, and the host here is a
# container whose entire purpose is that the Mac needs nothing installed.
#
# So the render node does not exist, and a Mesa built for it would be an
# unexercised megabyte in an immutable image. Instead: `-Drenderers=[]` and
# `-Dallocators=[]`, which leaves wlroots' pixman renderer compositing
# in software into DRM dumb buffers — a configuration wlroots supports
# precisely because virtual machines are common. It is slow and it is correct,
# and correctness is what a Phase 4 exit criterion is made of.
#
# Mesa arrives when there is a render node worth having: real hardware, or a VM
# tier that can supply virgl. The compositor makes the pixman renderer itself
# and rounds the corners of windows on top of it (src/compositor, Rounding.sb),
# so that day is this recipe and a second way of doing that.
#
# An image built with --with-lavapipe has a Mesa in it, and none of the above
# changes. base/recipes/mesa builds one driver — lavapipe, which rasterizes on
# the CPU — for applications that draw with Vulkan only. It brings no GL, no EGL and no gbm, so
# there is still nothing here for wlroots' GL renderer to use, and the check
# below still fails if this library grows a dependency on one.

RECIPE_SOURCE="wlroots"
RECIPE_DEPENDS="glibc-runtime wayland wayland-protocols libdrm pixman \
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
        `# See the header. No EGL, no gbm, and nothing from an` \
        `# optional Mesa either — it builds none of the three.` \
        -Drenderers=[] \
        -Dallocators=[] \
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
        `# libliftoff offloads composition onto hardware planes, which is a` \
        `# GPU optimization for a build that has decided not to use the GPU.` \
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
                  wlr_session_create wlr_xdg_shell_create wlr_scene_create; do
        grep -qx "$symbol" <<<"$symbols" || missing="$missing $symbol"
    done
    if [ -n "$missing" ]; then
        echo "wlroots: built without$missing — check the meson options above" >&2
        echo 'wlroots: nearby symbols that were exported:' >&2
        grep -E 'session|backend_create|allocator_create' <<<"$symbols" | sed 's/^/  /' >&2
        return 1
    fi

    # And the converse: an EGL renderer that crept back in would link against
    # libraries the image does not have. The optional Mesa
    # does not build them either, so this stays an assertion rather than becoming an
    # option somebody could turn on.
    if llvm-readelf --dynamic "$lib" | grep -q 'libEGL\|libgbm'; then
        echo 'wlroots: links against EGL/gbm, which the image does not ship' >&2
        return 1
    fi
}
