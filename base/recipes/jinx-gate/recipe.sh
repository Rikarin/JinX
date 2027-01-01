# shellcheck shell=bash
# jinx-gate — closes an application in and stands between it and the session, from
# src/Gate and src/Sandbox. `open` starts it for what it verified.

RECIPE_SOURCE=""
RECIPE_SABLE="Gate Sandbox Bundle Services Readings DBus DBusTesting Wire"
RECIPE_DEPENDS="glibc-runtime llvm-runtime jinx-libraries"

jinx_build() {
    jinx_sable_build Gate jinx-gate
    jinx_sable_build Sandbox jinx-confine
    # Nobody types their names.
    install -d "$DESTDIR/usr/lib/jinx"
    mv "$DESTDIR/usr/bin"/jinx-{gate,confine} "$DESTDIR/usr/lib/jinx/"
}

jinx_check() {
    local name said status
    for name in jinx-gate jinx-confine; do
        jinx_check_program "$DESTDIR/usr/lib/jinx/$name" || return 1
        # What it does not understand it does not start.
        status=0
        said="$("$QEMU" -L "$SYSROOT" "$DESTDIR/usr/lib/jinx/$name" --all -- /usr/bin/true 2>&1)" || status=$?
        [[ "$status" = 2 && "$said" == *"usage: $name"* ]] \
            || { echo "jinx-gate: $name does not run: $said" >&2; return 1; }
    done
}
