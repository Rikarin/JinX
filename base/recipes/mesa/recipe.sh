# shellcheck shell=bash
# Mesa: what drives a GPU for a program that draws with GL, which the compositor
# is where there is one.
#
# EGL, GLES 2 and gbm, and no Vulkan: lavapipe is a recipe of its own. No driver
# here needs LLVM. Each GPU has a driver of its own, and these are of what JinX
# runs on so far: a virtual machine.
#
#   virgl      the GPU of the host, where QEMU lends it
#   softpipe   none at all. It is slow, and the compositor draws by itself rather
#              than use it; it is for trying what is drawn with a GPU without one
#
# The drivers of the machines that #9 is to name belong here too, each for the
# architecture it is found on.

RECIPE_SOURCE="mesa"
RECIPE_DEPENDS="glibc-runtime llvm-runtime libdrm wayland wayland-protocols \
                wayland-scanner zlib zstd"

jinx_build() {
    meson setup "$BUILDDIR" "$SRCDIR" \
        --cross-file "$MESON_CROSS" \
        --native-file "$MESON_NATIVE" \
        --prefix=/usr \
        --buildtype=release \
        -Dgallium-drivers=virgl,softpipe \
        -Dvulkan-drivers=[] \
        -Dllvm=disabled \
        `# The compositor may not make memory that is written and then run.` \
        -Dexecmem=false \
        \
        -Degl=enabled \
        -Dgles2=enabled \
        -Dgbm=enabled \
        `# GLES is a part of it.` \
        -Dopengl=true \
        -Dgles1=disabled \
        `# There is no X server, and no second GL to choose between.` \
        -Dglx=disabled \
        -Dglvnd=disabled \
        -Dplatforms=wayland \
        -Degl-native-platform=drm \
        \
        `# What is drawn at a start was compiled at an earlier one.` \
        -Dshader-cache=enabled \
        -Dzstd=enabled \
        `# Workarounds for single applications, none of which is here.` \
        -Dxmlconfig=disabled \
        -Dexpat=disabled \
        -Dvideo-codecs=[] \
        -Dgallium-va=disabled \
        -Dgallium-rusticl=false \
        -Dlibunwind=disabled \
        -Dlmsensors=disabled \
        -Dvalgrind=disabled \
        -Dbuild-tests=false

    meson compile -C "$BUILDDIR" -j "$JOBS"
    DESTDIR="$DESTDIR" meson install -C "$BUILDDIR" --no-rebuild
}

jinx_check() {
    local lib machine header needed
    case "$JINX_ARCH" in arm64) machine=AArch64 ;; x86_64) machine=X86-64 ;; esac
    for lib in libEGL.so.1 libGLESv2.so.2 libgbm.so.1; do
        [ -e "$DESTDIR/usr/lib/$lib" ] || { echo "mesa: $lib missing" >&2; return 1; }
        header="$(llvm-readelf --file-header "$DESTDIR/usr/lib/$lib")"
        [[ "$header" == *"$machine"* ]] || { echo "mesa: $lib is not $machine" >&2; return 1; }
    done

    # The drivers, and what of them gbm looks for by its name.
    [ -e "$DESTDIR/usr/lib/gbm/dri_gbm.so" ] || { echo 'mesa: gbm has no back end' >&2; return 1; }
    lib="$(find "$DESTDIR/usr/lib" -maxdepth 1 -name 'libgallium*.so')"
    [ -n "$lib" ] || { echo 'mesa: no drivers' >&2; return 1; }
    needed="$(llvm-readelf --needed-libs "$lib")"
    [[ "$needed" != *libLLVM* ]] || { echo 'mesa: links LLVM, which the image does not have' >&2; return 1; }
}
