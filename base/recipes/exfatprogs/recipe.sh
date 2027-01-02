# shellcheck shell=bash
# exfatprogs — mkfs.exfat and fsck.exfat, for sticks and cards. The kernel has the file
# system itself.

RECIPE_SOURCE="exfatprogs"
RECIPE_DEPENDS="glibc-runtime"

jinx_build() {
    "$SRCDIR/configure" \
        --host="$TARGET_TRIPLE" \
        --prefix=/usr \
        --sbindir=/usr/bin \
        --disable-static

    make -j"$JOBS"
    make DESTDIR="$DESTDIR" install
}

jinx_check() {
    local program
    for program in mkfs.exfat fsck.exfat exfatlabel; do
        [ -x "$DESTDIR/usr/bin/$program" ] || { echo "exfatprogs: there is no $program" >&2; return 1; }
    done

    # It makes one, and finds that sound.
    truncate -s 16M "$BUILDDIR/trial"
    "$QEMU" -L "$SYSROOT" "$DESTDIR/usr/bin/mkfs.exfat" "$BUILDDIR/trial" > /dev/null
    "$QEMU" -L "$SYSROOT" "$DESTDIR/usr/bin/fsck.exfat" -n "$BUILDDIR/trial" > /dev/null
}
