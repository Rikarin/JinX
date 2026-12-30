# shellcheck shell=bash
# jinx-bundle — makes, signs and checks applications, from src/BundleTool. The
# image's own are packed with it, and signed at the end of the base's build.

RECIPE_SOURCE=""
RECIPE_SABLE="BundleTool Bundle"
RECIPE_DEPENDS="glibc-runtime llvm-runtime jinx-libraries"

jinx_build() {
    jinx_sable_build BundleTool jinx-bundle
}

jinx_check() {
    local said
    jinx_check_program "$DESTDIR/usr/bin/jinx-bundle" || return 1
    said="$("$QEMU" -L "$SYSROOT" "$DESTDIR/usr/bin/jinx-bundle" show /nowhere/None.app 2>&1 || true)"
    [[ "$said" == *'/nowhere/None.app is not an application'* ]] \
        || { echo "jinx-bundle: does not run: $said" >&2; return 1; }
}
