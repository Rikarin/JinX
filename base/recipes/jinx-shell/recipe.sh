# shellcheck shell=bash
# jinx-shell — the desktop shell, from src/Shell, and its wallpapers.

RECIPE_SOURCE=""
RECIPE_EXTRA_SOURCES="anbu platform"
RECIPE_SABLE="Shell SearchPanel CalculatorEngine Approval ApprovalDialog Bundle FileWork WorkProgress LoginPanel GlancePanel Glance Services DBus Folders Wallpaper Theme TopBar Desktop Dock DockLink DeviceLink Notices NoticeCenter ShellLink Players ControlCenter CapturePanel DBusTesting Wire Readings ProtocolScanner"
# Platform opens the libraries it needs as it runs. The fonts are the ones
# it looks for; DejaVu has the signs the others lack.
RECIPE_DEPENDS="glibc-runtime llvm-runtime jinx-libraries wayland libxkbcommon \
                jinx-protocols inter jetbrains-mono dejavu-fonts noto-fonts"

jinx_build() {
    jinx_sable_packages anbu=https://github.com/SableLang/Anbu \
                        platform=https://github.com/SableLang/Platform
    Shell/generate.sh "$(pkg-config --variable=pkgdatadir jinx-protocols)"
    jinx_sable_build Shell jinx-shell

    # Of the icons, which the program has in it.
    local symbols
    symbols="$(echo "$SABLE_HOME"/cache/git/checkouts/Anbu-*/"$(jinx-fetch --version anbu)"/src/Symbols)"
    install -D -m 644 -t "$DESTDIR/usr/share/licenses/material-design-icons" \
        "$symbols"/{MaterialDesignIcons,Apache-2.0}.LICENSE

    install -d "$DESTDIR/usr/share/jinx/wallpapers"
    install -m 644 Wallpaper/pictures/*.svg "$DESTDIR/usr/share/jinx/wallpapers/"
    # Started by the login.
    install -D -m 644 "$RECIPE_DIR/jinx-lock@.service" \
                      "$DESTDIR/usr/lib/systemd/system/jinx-lock@.service"
    install -D -m 644 "$RECIPE_DIR/jinx-shell@.service" \
                      "$DESTDIR/usr/lib/systemd/system/jinx-shell@.service"
    install -m 644 "$RECIPE_DIR/jinx-shell-approval@.socket" "$DESTDIR/usr/lib/systemd/system/"
    install -m 644 "$RECIPE_DIR"/jinx-power@.{socket,service} "$DESTDIR/usr/lib/systemd/system/"
}

jinx_check() {
    local binary="$DESTDIR/usr/bin/jinx-shell" machine header needed lib said
    case "$JINX_ARCH" in arm64) machine=AArch64 ;; x86_64) machine=X86-64 ;; esac
    header="$(llvm-readelf --file-header "$binary")"
    [[ "$header" == *"$machine"* ]] \
        || { echo 'jinx-shell: wrong machine type' >&2; return 1; }

    needed="$(llvm-readelf --needed-libs "$binary" | grep '\.so')"
    for lib in $needed; do
        [ -e "$SYSROOT/usr/lib/$lib" ] || [ -e "$DESTDIR/usr/lib/$lib" ] \
            || { echo "jinx-shell: needs $lib, which is not there" >&2; return 1; }
    done

    # It runs, up to where it finds no compositor.
    said="$(env -u WAYLAND_DISPLAY XDG_RUNTIME_DIR=/nonexistent HOME="$BUILDDIR" \
        "$QEMU" -L "$SYSROOT" "$binary" || true)"
    [[ "$said" == *'no session: '* ]] \
        || { echo "jinx-shell: does not start: $said" >&2; return 1; }
}
