# shellcheck shell=bash
# jinx-open — applications as folders, from src/Bundle: `open`, which starts
# them, and `jinx-bundle`, which makes them.

RECIPE_SOURCE=""
RECIPE_SABLE="Bundle"
RECIPE_DEPENDS="glibc-runtime llvm-runtime jinx-libraries"

jinx_build() {
    jinx_sable_build Bundle open
    jinx_sable_build Bundle jinx-bundle
    # Enabled by the jinx-system recipe.
    install -d "$DESTDIR/usr/lib/systemd/system"
    install -m 644 "$RECIPE_DIR"/jinx-open{.socket,@.service} \
                   "$DESTDIR/usr/lib/systemd/system/"
}

jinx_check() {
    local program machine header said
    case "$JINX_ARCH" in arm64) machine=AArch64 ;; x86_64) machine=X86-64 ;; esac
    for program in open jinx-bundle; do
        header="$(llvm-readelf --file-header "$DESTDIR/usr/bin/$program")"
        [[ "$header" == *"$machine"* ]] \
            || { echo "jinx-open: $program has the wrong machine type" >&2; return 1; }
    done

    # Only what is an application is asked for at all.
    said="$("$QEMU" -L "$SYSROOT" "$DESTDIR/usr/bin/open" /nowhere/None.app 2>&1 || true)"
    [[ "$said" == *'/nowhere/None.app is not an application'* ]] \
        || { echo "jinx-open: does not run: $said" >&2; return 1; }
}
