# shellcheck shell=bash
# jinx-compositor — JinX's window server, from src/Compositor.
#
# Its binding of wlroots is generated here, from the headers the wlroots recipe
# installed, so that every struct is laid out as the library it runs on has it.

RECIPE_SOURCE=""
RECIPE_SABLE="Compositor ProtocolScanner Spaces Wire"
RECIPE_DEPENDS="glibc-runtime llvm-runtime jinx-libraries wlroots mesa wayland wayland-protocols \
                wayland-scanner jinx-protocols libxkbcommon pixman \
                xkeyboard-config seatd"

jinx_build() {
    Compositor/generate.sh "$(pkg-config --variable=pkgdatadir jinx-protocols)" \
        --target="$SABLE_TRIPLE" --sysroot="$SYSROOT"
    jinx_sable_build Compositor jinx-compositor

    # Enabled by the jinx-system recipe.
    install -D -m 644 "$RECIPE_DIR/jinx-compositor.service" \
                      "$DESTDIR/usr/lib/systemd/system/jinx-compositor.service"
}

jinx_check() {
    local binary="$DESTDIR/usr/bin/jinx-compositor" machine header needed lib
    case "$JINX_ARCH" in arm64) machine=AArch64 ;; x86_64) machine=X86-64 ;; esac
    header="$(llvm-readelf --file-header "$binary")"
    [[ "$header" == *"$machine"* ]] \
        || { echo 'jinx-compositor: wrong machine type' >&2; return 1; }

    # What it is linked to has to be in the image, by the name it asks for.
    needed="$(llvm-readelf --needed-libs "$binary" | grep '\.so')"
    [[ "$needed" == *libwlroots-0.19.so* ]] \
        || { echo 'jinx-compositor: not linked to wlroots' >&2; return 1; }
    for lib in $needed; do
        [ -e "$SYSROOT/usr/lib/$lib" ] || [ -e "$DESTDIR/usr/lib/$lib" ] \
            || { echo "jinx-compositor: needs $lib, which is not there" >&2; return 1; }
    done

    # The offsets it works out are the ones C has in this wlroots. Running it
    # also shows that it loads.
    CC="$TARGET_TRIPLE-clang" Compositor/tests/layout.sh "$QEMU" -L "$SYSROOT" "$binary"
}
