# shellcheck shell=bash
# jinx-sound — the sound of the user's desktop: devices, volumes and the system's own
# sounds, from src/Sound. What plays and records is PipeWire.

RECIPE_SOURCE=""
RECIPE_SABLE="Sound Services DBus Bundle ServiceHost DBusTesting"
RECIPE_DEPENDS="glibc-runtime llvm-runtime jinx-libraries dbus alsa-lib pipewire wireplumber"

jinx_build() {
    jinx_sable_build Sound jinx-sound
    install -D -m 644 -t "$DESTDIR/usr/lib/systemd/user" "$RECIPE_DIR/jinx-sound.service"
    install -D -m 644 -t "$DESTDIR/usr/share/dbus-1/services" "$RECIPE_DIR/io.jinx.Sound.service"
}

jinx_check() {
    local binary="$DESTDIR/usr/bin/jinx-sound" machine header needed lib said
    case "$JINX_ARCH" in arm64) machine=AArch64 ;; x86_64) machine=X86-64 ;; esac
    header="$(llvm-readelf --file-header "$binary")"
    [[ "$header" == *"$machine"* ]] \
        || { echo 'jinx-sound: wrong machine type' >&2; return 1; }

    needed="$(llvm-readelf --needed-libs "$binary" | grep '\.so')"
    for lib in $needed; do
        [ -e "$SYSROOT/usr/lib/$lib" ] || [ -e "$DESTDIR/usr/lib/$lib" ] \
            || { echo "jinx-sound: needs $lib, which is not there" >&2; return 1; }
    done

    # It runs, up to where it finds no bus.
    said="$(env -u DBUS_SESSION_BUS_ADDRESS XDG_RUNTIME_DIR=/nonexistent \
        "$QEMU" -L "$SYSROOT" "$binary" 2>&1 || true)"
    [[ "$said" == *'a service did not start'* ]] \
        || { echo "jinx-sound: does not start: $said" >&2; return 1; }
}
