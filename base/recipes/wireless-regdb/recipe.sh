# shellcheck shell=bash
# Which radio channels are allowed in which country. The kernel reads it itself, and
# takes it for the signature of who keeps it.

RECIPE_SOURCE="wireless-regdb"
RECIPE_DEPENDS=""

jinx_build() {
    # As it came: made anew it would have another signature.
    install -D -m 644 -t "$DESTDIR/usr/lib/firmware" "$SRCDIR/regulatory.db" "$SRCDIR/regulatory.db.p7s"
}

jinx_check() {
    [ "$(head -c 4 "$DESTDIR/usr/lib/firmware/regulatory.db")" = RGDB ] \
        || { echo 'wireless-regdb: this is no such database' >&2; return 1; }
}
