# shellcheck shell=bash
# jinx-hello — the smallest Anbu application, from src/hello: a window with a
# button and a text box, which the graphics check types and clicks into.

RECIPE_SOURCE=""
RECIPE_EXTRA_SOURCES="anbu platform"
RECIPE_SABLE="hello"
# Platform opens the libraries it needs as it runs. The font is the one it
# looks for.
RECIPE_DEPENDS="glibc-runtime llvm-runtime wayland libxkbcommon dbus inter jetbrains-mono dejavu-fonts"

jinx_build() {
    jinx_sable_packages anbu=https://github.com/SableLang/Anbu \
                        platform=https://github.com/SableLang/Platform
    jinx_sable_build hello jinx-hello
    # The service is what the graphics check starts. The socket is for the dock,
    # and is enabled by the jinx-system recipe.
    install -d "$DESTDIR/usr/lib/systemd/system"
    install -m 644 "$RECIPE_DIR"/jinx-hello{.service,.socket,@.service} \
                   "$DESTDIR/usr/lib/systemd/system/"
    install -D -m 644 hello/io.jinx.Hello.svg \
                      "$DESTDIR/usr/share/jinx/applications/io.jinx.Hello.svg"
}

jinx_check() {
    local binary="$DESTDIR/usr/bin/jinx-hello" machine header needed lib said
    case "$JINX_ARCH" in arm64) machine=AArch64 ;; x86_64) machine=X86-64 ;; esac
    header="$(llvm-readelf --file-header "$binary")"
    [[ "$header" == *"$machine"* ]] \
        || { echo 'jinx-hello: wrong machine type' >&2; return 1; }

    needed="$(llvm-readelf --needed-libs "$binary" | grep '\.so')"
    for lib in $needed; do
        [ -e "$SYSROOT/usr/lib/$lib" ] \
            || { echo "jinx-hello: needs $lib, which is not there" >&2; return 1; }
    done

    # It runs, up to where it finds no compositor.
    said="$(env -u WAYLAND_DISPLAY XDG_RUNTIME_DIR=/nonexistent HOME="$BUILDDIR" \
        "$QEMU" -L "$SYSROOT" "$binary" || true)"
    [[ "$said" == *'JINX-HELLO: no window: '* ]] \
        || { echo "jinx-hello: does not start: $said" >&2; return 1; }
}
