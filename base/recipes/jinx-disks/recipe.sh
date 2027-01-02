# shellcheck shell=bash
# jinx-disks — sticks, disks, images and shared folders, from src/Disks.

RECIPE_SOURCE=""
RECIPE_SABLE="Disks Services DBus ServiceHost Bundle DBusTesting"
RECIPE_DEPENDS="glibc-runtime llvm-runtime jinx-libraries dbus systemd dosfstools exfatprogs e2fsprogs btrfs-progs"

jinx_build() {
    jinx_sable_build Disks jinx-disks
    install -D -m 644 -t "$DESTDIR/usr/lib/systemd/system" "$RECIPE_DIR/jinx-disks.service"
    install -D -m 644 -t "$DESTDIR/usr/share/dbus-1/system-services" "$RECIPE_DIR/io.jinx.Disks.service"
    install -D -m 644 -t "$DESTDIR/usr/share/dbus-1/system.d" "$RECIPE_DIR/io.jinx.Disks.conf"
    # Who is at the screen uses what is put in, and an administrator the rest (jinx-approval).
    install -D -m 644 -t "$DESTDIR/usr/share/polkit-1/actions" "$RECIPE_DIR/io.jinx.Disks.policy"
    install -D -m 644 -t "$DESTDIR/usr/share/zsh/site-functions" "$RECIPE_DIR/_jinx-disks"
}

jinx_check() {
    local said program
    jinx_check_program "$DESTDIR/usr/bin/jinx-disks"

    # It runs, up to where it finds no bus.
    said="$(DBUS_SYSTEM_BUS_ADDRESS=unix:path=/nonexistent \
        "$QEMU" -L "$SYSROOT" "$DESTDIR/usr/bin/jinx-disks" 2>&1 || true)"
    [[ "$said" == *'a service did not start'* ]] \
        || { echo "jinx-disks: does not run: $said" >&2; return 1; }

    # What it makes and checks each file system with (src/Disks/src/Work.sb).
    for program in mkfs.vfat fsck.fat mkfs.exfat fsck.exfat mkfs.ext4 e2fsck mkfs.btrfs btrfs; do
        [ -x "$SYSROOT/usr/bin/$program" ] || { echo "jinx-disks: there is no $program" >&2; return 1; }
    done
}
