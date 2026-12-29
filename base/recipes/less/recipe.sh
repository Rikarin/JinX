# shellcheck shell=bash
# less: the pager of man, of systemd's tools and of the user.
#
# Its history is in the user's home: ~/.local/state/lesshst, or ~/.lesshst where
# there is no such folder.

RECIPE_SOURCE="less"
RECIPE_DEPENDS="glibc-runtime ncurses"

jinx_build() {
    CFLAGS=-O2 LDFLAGS=-s "$SRCDIR/configure" \
        --host="$TARGET_TRIPLE" \
        --prefix=/usr \
        --sysconfdir=/etc \
        --with-regex=posix \
        --with-secure=no \
        --with-editor=vi

    make -j"$JOBS"
    make DESTDIR="$DESTDIR" install
}

jinx_check() {
    jinx_check_program "$DESTDIR/usr/bin/less" || return 1

    local out
    out="$("$QEMU" -L "$SYSROOT" "$DESTDIR/usr/bin/less" --version)"
    [[ "$out" == "less $(jinx-fetch --version less) "*'POSIX regular expressions'* ]] \
        || { echo "less: unexpected version: $out" >&2; return 1; }
}
