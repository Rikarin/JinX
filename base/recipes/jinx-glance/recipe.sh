# shellcheck shell=bash
# jinx-glance — what is in a file without opening it, from src/GlanceService, and
# the program that looks at the kinds every system knows, from src/Glance.

RECIPE_SOURCE=""
RECIPE_SABLE="GlanceService Glance Bundle Sandbox ServiceHost Services DBus DBusTesting"
# jinx-gate has jinx-confine, by which each program is closed in.
RECIPE_DEPENDS="glibc-runtime llvm-runtime jinx-libraries dbus jinx-gate"

jinx_build() {
    jinx_sable_build GlanceService jinx-glances
    jinx_sable_build Glance jinx-glance-maker
    # Nobody types their names.
    install -d "$DESTDIR/usr/lib/jinx"
    mv "$DESTDIR/usr/bin"/jinx-{glances,glance-maker} "$DESTDIR/usr/lib/jinx/"
    # It is started by the first who asks.
    install -D -m 644 -t "$DESTDIR/usr/lib/systemd/user" "$RECIPE_DIR/jinx-glances.service"
    install -D -m 644 -t "$DESTDIR/usr/share/dbus-1/services" "$RECIPE_DIR/io.jinx.Glances.service"
}

jinx_check() {
    local folder="$DESTDIR/usr/lib/jinx" said work
    jinx_check_program "$folder/jinx-glances" "$folder/jinx-glance-maker" || return 1

    # It looks at a file.
    work="$(mktemp -d)"
    echo 'some words' > "$work/file"
    said="$(HOME="$work" "$QEMU" -L "$SYSROOT" "$folder/jinx-glance-maker" 256 "$work/file" 2>&1)" \
        || { echo "jinx-glance: jinx-glance-maker does not run: $said" >&2; return 1; }
    [[ "$(cat "$work/glance")" == *'"kind":"text"'*'some words' ]] \
        || { echo 'jinx-glance: jinx-glance-maker sees no text' >&2; return 1; }
    rm -rf "$work"

    # And the service runs, up to where it finds no bus.
    said="$(env -u DBUS_SESSION_BUS_ADDRESS XDG_RUNTIME_DIR=/nonexistent \
        "$QEMU" -L "$SYSROOT" "$folder/jinx-glances" 2>&1 || true)"
    [[ "$said" == *'a service did not start'* ]] \
        || { echo "jinx-glance: jinx-glances does not start: $said" >&2; return 1; }
}
