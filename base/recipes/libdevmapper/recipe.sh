# shellcheck shell=bash
# libdevmapper — the kernel's device mapper, for cryptsetup and dm-verity.
#
# It comes in LVM2's source, of which nothing else is built: a volume manager is
# what Btrfs is here.

RECIPE_SOURCE="lvm2"
RECIPE_DEPENDS="glibc-runtime util-linux libudev"

jinx_build() {
    "$SRCDIR/configure" \
        --host="$TARGET_TRIPLE" \
        --prefix=/usr \
        --libdir=/usr/lib \
        --sbindir=/usr/bin \
        --with-usrlibdir=/usr/lib \
        --with-usrsbindir=/usr/bin \
        --with-udevdir=/usr/lib/udev/rules.d \
        --with-default-dm-run-dir=/run \
        --enable-pkgconfig \
        `# udev makes the nodes in /dev, and what makes a device waits for it.` \
        --enable-udev_sync \
        --enable-udev_rules \
        --disable-selinux \
        --disable-readline \
        --disable-dmeventd \
        --disable-nls \
        --with-thin=none \
        --with-cache=none \
        --with-vdo=none \
        --with-writecache=none \
        --with-integrity=none

    make -j"$JOBS" device-mapper
    make DESTDIR="$DESTDIR" install_device-mapper
    chmod u+w "$DESTDIR"/usr/lib/libdevmapper.so.* "$DESTDIR/usr/bin/dmsetup"
}

jinx_check() {
    local missing=''
    for required in usr/lib/libdevmapper.so.1.02 usr/lib/pkgconfig/devmapper.pc \
                    usr/bin/dmsetup usr/lib/udev/rules.d/10-dm.rules; do
        [ -e "$DESTDIR/$required" ] || missing="$missing $required"
    done
    [ -z "$missing" ] || { echo "libdevmapper: missing$missing" >&2; return 1; }
}
