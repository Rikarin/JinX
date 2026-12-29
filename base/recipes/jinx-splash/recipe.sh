# shellcheck shell=bash
# jinx-splash — the bar under the logo while the system starts, from
# src/Splash. The logo is the kernel's (see the linux recipe).

RECIPE_SOURCE=""
RECIPE_SABLE="Splash"
RECIPE_DEPENDS="glibc-runtime llvm-runtime jinx-libraries"

jinx_build() {
    jinx_sable_build Splash jinx-splash
    # Enabled by the jinx-system recipe.
    install -D -m 644 "$RECIPE_DIR/jinx-splash.service" \
                      "$DESTDIR/usr/lib/systemd/system/jinx-splash.service"
}

jinx_check() {
    local machine header said
    case "$JINX_ARCH" in arm64) machine=AArch64 ;; x86_64) machine=X86-64 ;; esac
    header="$(llvm-readelf --file-header "$DESTDIR/usr/bin/jinx-splash")"
    [[ "$header" == *"$machine"* ]] \
        || { echo 'jinx-splash: wrong machine type' >&2; return 1; }

    # It runs, up to where a build container has no screen.
    said="$("$QEMU" -L "$SYSROOT" "$DESTDIR/usr/bin/jinx-splash" || true)"
    [[ "$said" == *'no screen to draw on'* ]] \
        || { echo "jinx-splash: does not start: $said" >&2; return 1; }
}
