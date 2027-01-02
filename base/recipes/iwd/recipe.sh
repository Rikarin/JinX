# shellcheck shell=bash
# iwd: Wi-Fi. It finds networks, joins them and keeps their passwords; addresses are
# systemd-networkd's. Its cryptography is the kernel's (linux/config/jinx.config).

RECIPE_SOURCE="iwd"
RECIPE_DEPENDS="glibc-runtime dbus systemd wireless-regdb"

jinx_build() {
    # ell, which it is made with, is within it.
    "$SRCDIR/configure" \
        --host="$TARGET_TRIPLE" \
        --prefix=/usr \
        --sysconfdir=/etc \
        --localstatedir=/var \
        --libexecdir=/usr/lib \
        --disable-external-ell \
        --enable-daemon \
        --enable-dbus-policy \
        --with-dbus-datadir=/usr/share \
        --enable-systemd-service \
        --with-systemd-unitdir=/usr/lib/systemd/system \
        --with-systemd-networkdir=/usr/lib/systemd/network \
        --with-systemd-modloaddir=/usr/lib/modules-load.d \
        `# jinx-network is what people ask, and iwctl would need readline.` \
        --disable-client \
        --disable-libedit \
        --disable-monitor \
        --disable-manual-pages \
        --disable-wired \
        --disable-hwsim \
        --disable-tools \
        --disable-ofono

    make -j"$JOBS"
    make DESTDIR="$DESTDIR" install
    install -D -m 644 "$RECIPE_DIR/main.conf" "$DESTDIR/etc/iwd/main.conf"
}

jinx_check() {
    local said required
    for required in usr/lib/iwd usr/lib/systemd/system/iwd.service usr/share/dbus-1/system.d/iwd-dbus.conf; do
        [ -e "$DESTDIR/$required" ] || { echo "iwd: $required missing" >&2; return 1; }
    done
    said="$("$QEMU" -L "$SYSROOT" "$DESTDIR/usr/lib/iwd" --version)"
    [ "$said" = "$(jinx-fetch --version iwd)" ] || { echo "iwd: does not run: $said" >&2; return 1; }
}
