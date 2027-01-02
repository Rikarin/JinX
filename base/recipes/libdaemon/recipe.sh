# shellcheck shell=bash
# libdaemon, for avahi-daemon alone.

RECIPE_SOURCE="libdaemon"
RECIPE_DEPENDS="glibc-runtime"

jinx_build() {
    # Of 2009: its config.sub does not know arm64.
    ( cd "$SRCDIR" && autoreconf -fi >/dev/null )

    # What it would run to see that setpgrp takes no argument.
    ac_cv_func_setpgrp_void=yes "$SRCDIR/configure" \
        --host="$TARGET_TRIPLE" \
        --prefix=/usr \
        --libdir=/usr/lib \
        --localstatedir=/run \
        --disable-static \
        --disable-lynx \
        --disable-examples

    make -j"$JOBS"
    make DESTDIR="$DESTDIR" install
    rm -rf "$DESTDIR/usr/share/doc"
}

jinx_check() {
    [ -e "$DESTDIR/usr/lib/libdaemon.so.0" ] || { echo 'libdaemon: no library' >&2; return 1; }
}
