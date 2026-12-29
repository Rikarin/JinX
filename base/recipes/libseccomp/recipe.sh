# shellcheck shell=bash
# libseccomp — filters of system calls, written as rules.
#
# systemd turns SystemCallFilter=, RestrictAddressFamilies=, MemoryDenyWriteExecute=
# and their like into seccomp programs with it. Without it those lines in a unit
# are read and do nothing.

RECIPE_SOURCE="libseccomp"
RECIPE_DEPENDS="glibc-runtime"

jinx_build() {
    "$SRCDIR/configure" \
        --host="$TARGET_TRIPLE" \
        --prefix=/usr \
        --libdir=/usr/lib \
        --disable-static \
        --disable-python

    make -j"$JOBS"
    make DESTDIR="$DESTDIR" install
    rm -f "$DESTDIR"/usr/lib/*.la "$DESTDIR/usr/bin/scmp_sys_resolver"
}

jinx_check() {
    [ -e "$DESTDIR/usr/lib/libseccomp.so.2" ] || { echo 'libseccomp: libseccomp.so.2 missing' >&2; return 1; }
}
