# shellcheck shell=bash
# SDL 3 — windows and input, for applications through Platform.
#
# Platform's `platform-desktop` opens libSDL3.so.0 as the program runs. It is in
# the base because every application with a window needs it, and because a fix
# to it should not mean rebuilding them all. A native Wayland backend in
# Platform is to replace it.
#
# Only what `platform-desktop` calls is built: windows, input, gamepads, power
# and file dialogs. Sound, the camera and drawing are other packages of
# Platform's, which do not use SDL.

RECIPE_SOURCE="sdl3"
RECIPE_DEPENDS="glibc-runtime wayland wayland-protocols wayland-scanner \
                libxkbcommon dbus systemd vulkan-headers"

jinx_build() {
    # SDL leaves Wayland out where pkg-config knows no EGL, also with OpenGL
    # off, when it uses nothing of it. The image has none, so it is told of an
    # empty one (#130).
    mkdir -p "$BUILDDIR/pkgconfig"
    printf 'Name: egl\nDescription: none, for SDL to look for\nVersion: 1.5\n' \
        > "$BUILDDIR/pkgconfig/egl.pc"

    PKG_CONFIG_PATH="$BUILDDIR/pkgconfig" \
    cmake -G Ninja -S "$SRCDIR" -B "$BUILDDIR" \
        -DCMAKE_TOOLCHAIN_FILE="$CMAKE_TOOLCHAIN" \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX=/usr \
        -DCMAKE_INSTALL_LIBDIR=lib \
        -DSDL_SHARED=ON \
        -DSDL_STATIC=OFF \
        -DSDL_TEST_LIBRARY=OFF \
        -DSDL_TESTS=OFF \
        -DSDL_EXAMPLES=OFF \
        -DSDL_RPATH=OFF \
        -DSDL_CCACHE=OFF \
        \
        -DSDL_VIDEO=ON \
        -DSDL_JOYSTICK=ON \
        -DSDL_HAPTIC=ON \
        -DSDL_HIDAPI=ON \
        -DSDL_POWER=ON \
        -DSDL_DIALOG=ON \
        -DSDL_AUDIO=OFF \
        -DSDL_GPU=OFF \
        -DSDL_RENDER=OFF \
        -DSDL_CAMERA=OFF \
        -DSDL_SENSOR=OFF \
        -DSDL_TRAY=OFF \
        \
        `# One window system. The dummy and offscreen drivers let a program` \
        `# run where there is no compositor, which its tests do.` \
        -DSDL_WAYLAND=ON \
        -DSDL_DUMMYVIDEO=ON \
        -DSDL_OFFSCREEN=ON \
        -DSDL_X11=OFF \
        -DSDL_KMSDRM=OFF \
        -DSDL_RPI=OFF \
        -DSDL_ROCKCHIP=OFF \
        -DSDL_OPENVR=OFF \
        `# An application draws its own title bar.` \
        -DSDL_WAYLAND_LIBDECOR=OFF \
        \
        `# Vulkan is the graphics interface; the image has no OpenGL.` \
        -DSDL_VULKAN=ON \
        -DSDL_OPENGL=OFF \
        -DSDL_OPENGLES=OFF \
        \
        -DSDL_DBUS=ON \
        -DSDL_LIBUDEV=ON \
        `# Input methods come through the compositor's text-input protocol.` \
        -DSDL_IBUS=OFF \
        -DSDL_LIBURING=OFF \
        -DSDL_HIDAPI_LIBUSB=OFF \
        -DSDL_LIBICONV=OFF

    DESTDIR="$DESTDIR" ninja -C "$BUILDDIR" -j "$JOBS" install
}

jinx_check() {
    local library="$DESTDIR/usr/lib/libSDL3.so.0" machine header symbols name
    [ -e "$library" ] || { echo 'sdl3: libSDL3.so.0 missing' >&2; return 1; }

    case "$JINX_ARCH" in arm64) machine=AArch64 ;; x86_64) machine=X86-64 ;; esac
    header="$(llvm-readelf --file-header "$library")"
    [[ "$header" == *"$machine"* ]] \
        || { echo 'sdl3: wrong machine type' >&2; return 1; }

    symbols="$(llvm-nm --defined-only --dynamic "$library" | awk '{ print $NF }')"
    grep -q '^SDL_CreateWindow' <<<"$symbols" \
        || { echo 'sdl3: SDL_CreateWindow not exported' >&2; return 1; }

    # What it opens as it runs is in no list of what it needs: a driver whose
    # library was not found is left out without a word, and there is then no
    # window. So each name is looked for in it, and in the image.
    for name in libwayland-client.so.0 libwayland-cursor.so.0 \
                libxkbcommon.so.0 libdbus-1.so.3 libudev.so.1; do
        grep -qaF "$name" "$library" \
            || { echo "sdl3: built without $name" >&2; return 1; }
        [ -e "$SYSROOT/usr/lib/$name" ] \
            || { echo "sdl3: $name is not in the image" >&2; return 1; }
    done
}
