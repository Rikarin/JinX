# shellcheck shell=bash
# jinx-picker — the window in which files and folders are chosen, from
# src/picker, for whatever asks the desktop portal.

RECIPE_SOURCE=""
RECIPE_EXTRA_SOURCES="anbu platform"
RECIPE_SABLE="picker app folders"
# Platform opens the libraries it needs as it runs.
RECIPE_DEPENDS="glibc-runtime llvm-runtime wayland libxkbcommon dbus inter jetbrains-mono dejavu-fonts"

jinx_build() {
    jinx_sable_packages anbu=https://github.com/SableLang/Anbu \
                        platform=https://github.com/SableLang/Platform
    jinx_sable_build picker jinx-picker
    # Of the icons, which the program has in it.
    local symbols
    symbols="$(echo "$SABLE_HOME"/cache/git/checkouts/Anbu-*/*/src/Symbols)"
    install -D -m 644 -t "$DESTDIR/usr/share/licenses/material-design-icons" \
        "$symbols"/{MaterialDesignIcons,Apache-2.0}.LICENSE
    # Enabled by the jinx-system recipe.
    install -d "$DESTDIR/usr/lib/systemd/system"
    install -m 644 "$RECIPE_DIR"/jinx-picker{.socket,@.service} \
                   "$DESTDIR/usr/lib/systemd/system/"
}

jinx_check() {
    local binary="$DESTDIR/usr/bin/jinx-picker" machine header needed lib said
    case "$JINX_ARCH" in arm64) machine=AArch64 ;; x86_64) machine=X86-64 ;; esac
    header="$(llvm-readelf --file-header "$binary")"
    [[ "$header" == *"$machine"* ]] \
        || { echo 'jinx-picker: wrong machine type' >&2; return 1; }

    needed="$(llvm-readelf --needed-libs "$binary" | grep '\.so')"
    for lib in $needed; do
        [ -e "$SYSROOT/usr/lib/$lib" ] \
            || { echo "jinx-picker: needs $lib, which is not there" >&2; return 1; }
    done

    # It runs, up to where it finds no compositor, and answers that nothing was
    # chosen only to a question.
    said="$(env -u WAYLAND_DISPLAY XDG_RUNTIME_DIR=/nonexistent HOME="$BUILDDIR" \
        "$QEMU" -L "$SYSROOT" "$binary" <<< '{"kind": "file"}' 2>&1 || true)"
    [[ "$said" == *'io.jinx.Picker: no window: '* ]] \
        || { echo "jinx-picker: does not start: $said" >&2; return 1; }
}
