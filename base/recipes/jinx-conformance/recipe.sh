# shellcheck shell=bash
# jinx-conformance — whether a running system is what docs/design.md promises,
# from src/Conformance. What is promised is in the promises.json of each recipe,
# which build-base.sh installs, and base-sanity.sh has this program read them all.

RECIPE_SOURCE=""
RECIPE_SABLE="Conformance"
RECIPE_DEPENDS="glibc-runtime llvm-runtime jinx-libraries"

jinx_build() {
    jinx_sable_build Conformance jinx-conformance
    install -D -m 644 -t "$DESTDIR/usr/share/zsh/site-functions" "$RECIPE_DIR/_jinx-conformance"
}

jinx_check() {
    local machine header said
    case "$JINX_ARCH" in arm64) machine=AArch64 ;; x86_64) machine=X86-64 ;; esac
    header="$(llvm-readelf --file-header "$DESTDIR/usr/bin/jinx-conformance")"
    [[ "$header" == *"$machine"* ]] \
        || { echo 'jinx-conformance: wrong machine type' >&2; return 1; }

    # It runs, and does not take a system nothing is promised of for a good one.
    if said="$("$QEMU" -L "$SYSROOT" "$DESTDIR/usr/bin/jinx-conformance" /nonexistent 2>&1)"; then
        echo 'jinx-conformance: passes with nothing to check' >&2; return 1
    fi
    [[ "$said" == *'nothing is promised in /nonexistent'* ]] \
        || { echo "jinx-conformance: does not start: $said" >&2; return 1; }
}
