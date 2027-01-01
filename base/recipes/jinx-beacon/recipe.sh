# shellcheck shell=bash
# jinx-beacon — the search index, from src/Beacon: its service, which is its command
# line as well, and the program that reads what is more than a text.

RECIPE_SOURCE=""
RECIPE_EXTRA_SOURCES="clients"
RECIPE_SABLE="Beacon Glance Readings Bundle Sandbox ServiceHost Services DBus DBusTesting"
# jinx-gate has jinx-confine, by which that one is closed in.
RECIPE_DEPENDS="glibc-runtime llvm-runtime jinx-libraries dbus sqlite jinx-gate"

jinx_build() {
    jinx_sable_packages clients=https://github.com/SableLang/Clients
    jinx_sable_build Beacon jinx-beacon
    jinx_sable_build Beacon jinx-beacon-reader
    # Nobody types its name.
    install -d "$DESTDIR/usr/lib/jinx"
    mv "$DESTDIR/usr/bin/jinx-beacon-reader" "$DESTDIR/usr/lib/jinx/"
    # It is enabled by the jinx-system recipe.
    install -D -m 644 -t "$DESTDIR/usr/lib/systemd/user" "$RECIPE_DIR/jinx-beacon.service"
    install -D -m 644 -t "$DESTDIR/usr/share/dbus-1/services" "$RECIPE_DIR/io.jinx.Search.service"
    install -D -m 644 -t "$DESTDIR/usr/share/zsh/site-functions" "$RECIPE_DIR/_jinx-beacon"
}

jinx_check() {
    local service="$DESTDIR/usr/bin/jinx-beacon" reader="$DESTDIR/usr/lib/jinx/jinx-beacon-reader" said work
    jinx_check_program "$service" "$reader" || return 1

    # It reads a page.
    work="$(mktemp -d)"
    echo '<p>An <b>alba</b>tross</p>' > "$work/page.html"
    said="$(HOME="$work" "$QEMU" -L "$SYSROOT" "$reader" "$work/page.html" 2>&1)" \
        || { echo "jinx-beacon: jinx-beacon-reader does not run: $said" >&2; return 1; }
    [[ "$(cat "$work/words")" == *'An albatross'* ]] \
        || { echo 'jinx-beacon: jinx-beacon-reader sees no words' >&2; return 1; }
    rm -rf "$work"

    # And the service runs, up to where it finds no bus.
    said="$(env -u DBUS_SESSION_BUS_ADDRESS XDG_RUNTIME_DIR=/nonexistent \
        "$QEMU" -L "$SYSROOT" "$service" 2>&1 || true)"
    [[ "$said" == *'a service did not start'* ]] \
        || { echo "jinx-beacon: does not start: $said" >&2; return 1; }
}
