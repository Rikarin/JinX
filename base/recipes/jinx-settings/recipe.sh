# shellcheck shell=bash
# jinx-settings — the user's settings, from src/Settings. Files are asked for there
# too, and shown by jinx-picker.

RECIPE_SOURCE=""
RECIPE_EXTRA_SOURCES="clients"
RECIPE_SABLE="Settings SettingsStore Services Folders Bundle DBus ServiceHost DBusTesting"
RECIPE_DEPENDS="glibc-runtime llvm-runtime jinx-libraries dbus sqlite"

jinx_build() {
    jinx_sable_packages clients=https://github.com/SableLang/Clients
    jinx_sable_build Settings jinx-settings
    # It is enabled by the jinx-system recipe.
    install -d "$DESTDIR/usr/lib/systemd/user" "$DESTDIR/usr/share/dbus-1/services"
    install -m 644 "$RECIPE_DIR/jinx-settings.service" "$DESTDIR/usr/lib/systemd/user/"
    install -m 644 "$RECIPE_DIR/org.freedesktop.portal.Desktop.service" \
                   "$RECIPE_DIR/io.jinx.Settings.service" \
                   "$DESTDIR/usr/share/dbus-1/services/"
    install -D -m 644 -t "$DESTDIR/usr/share/zsh/site-functions" "$RECIPE_DIR/_jinx-settings"
}

jinx_check() {
    local binary="$DESTDIR/usr/bin/jinx-settings" machine header needed lib said
    case "$JINX_ARCH" in arm64) machine=AArch64 ;; x86_64) machine=X86-64 ;; esac
    header="$(llvm-readelf --file-header "$binary")"
    [[ "$header" == *"$machine"* ]] \
        || { echo 'jinx-settings: wrong machine type' >&2; return 1; }

    needed="$(llvm-readelf --needed-libs "$binary" | grep '\.so')"
    for lib in $needed; do
        [ -e "$SYSROOT/usr/lib/$lib" ] || [ -e "$DESTDIR/usr/lib/$lib" ] \
            || { echo "jinx-settings: needs $lib, which is not there" >&2; return 1; }
    done

    # It runs, up to where it finds no bus.
    said="$(env -u DBUS_SESSION_BUS_ADDRESS XDG_RUNTIME_DIR=/nonexistent \
        "$QEMU" -L "$SYSROOT" "$binary" 2>&1 || true)"
    [[ "$said" == *'a service did not start'* ]] \
        || { echo "jinx-settings: does not start: $said" >&2; return 1; }
}
