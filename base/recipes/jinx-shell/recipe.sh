# shellcheck shell=bash
# jinx-shell — the desktop shell, from src/shell, and its wallpapers.

RECIPE_SOURCE=""
RECIPE_EXTRA_SOURCES="platform"
RECIPE_SABLE="shell wallpaper"
# Platform opens the libraries it needs as it runs.
RECIPE_DEPENDS="glibc-runtime llvm-runtime wayland libxkbcommon"

jinx_build() {
    jinx_sable_packages platform=https://github.com/SableLang/Platform
    jinx_sable_build shell jinx-shell

    install -d "$DESTDIR/usr/share/jinx/wallpapers"
    install -m 644 wallpaper/pictures/*.svg "$DESTDIR/usr/share/jinx/wallpapers/"
    # Enabled by the jinx-system recipe.
    install -D -m 644 "$RECIPE_DIR/jinx-shell.service" \
                      "$DESTDIR/usr/lib/systemd/system/jinx-shell.service"
}

jinx_check() {
    local binary="$DESTDIR/usr/bin/jinx-shell" machine header needed lib said
    case "$JINX_ARCH" in arm64) machine=AArch64 ;; x86_64) machine=X86-64 ;; esac
    header="$(llvm-readelf --file-header "$binary")"
    [[ "$header" == *"$machine"* ]] \
        || { echo 'jinx-shell: wrong machine type' >&2; return 1; }

    needed="$(llvm-readelf --needed-libs "$binary" | grep '\.so')"
    for lib in $needed; do
        [ -e "$SYSROOT/usr/lib/$lib" ] \
            || { echo "jinx-shell: needs $lib, which is not there" >&2; return 1; }
    done

    # It runs, up to where it finds no compositor.
    said="$(env -u WAYLAND_DISPLAY XDG_RUNTIME_DIR=/nonexistent HOME="$BUILDDIR" \
        "$QEMU" -L "$SYSROOT" "$binary" || true)"
    [[ "$said" == *'no session: '* ]] \
        || { echo "jinx-shell: does not start: $said" >&2; return 1; }
}
