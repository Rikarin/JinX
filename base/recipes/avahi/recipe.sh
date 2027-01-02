# shellcheck shell=bash
# Avahi: names that end in .local and services on the local network, by multicast DNS. It
# is the only one here that speaks it: systemd-resolved does not (-Ddefault-mdns=no), and
# nearby.nft lets no other program send it.

RECIPE_SOURCE="avahi"
RECIPE_DEPENDS="glibc-runtime dbus expat libdaemon systemd"

jinx_build() {
    ( cd "$SRCDIR" && autoreconf -fi >/dev/null )

    # The daemon and its library, which CUPS has. The rest is for other desktops, for
    # other languages and for what systemd does here.
    "$SRCDIR/configure" \
        --host="$TARGET_TRIPLE" \
        --prefix=/usr \
        --sbindir=/usr/bin \
        --libdir=/usr/lib \
        --sysconfdir=/etc \
        --localstatedir=/var \
        --runstatedir=/run \
        --disable-static \
        --with-distro=none \
        --enable-dbus \
        --with-dbus-sys=/usr/share/dbus-1/system.d \
        --with-systemdsystemunitdir=/usr/lib/systemd/system \
        --with-xml=expat \
        --enable-libdaemon \
        --enable-libsystemd \
        --with-avahi-user=avahi \
        --with-avahi-group=avahi \
        --with-avahi-priv-access-group=avahi \
        --disable-glib \
        --disable-gobject \
        --disable-libevent \
        --disable-qt3 \
        --disable-qt4 \
        --disable-qt5 \
        --disable-gtk \
        --disable-gtk3 \
        --disable-gdbm \
        --disable-dbm \
        --disable-python \
        --disable-mono \
        --disable-monodoc \
        --disable-autoipd \
        --disable-dnsconfd \
        --disable-doxygen-doc \
        --disable-core-docs \
        --disable-manpages \
        --disable-tests \
        --disable-compat-libdns_sd \
        --disable-compat-howl

    make -j"$JOBS"
    make DESTDIR="$DESTDIR" install

    # Its configuration is written as it starts, by jinx-nearby. Services are announced by
    # those who have them, and not by files.
    rm -rf "$DESTDIR/etc/avahi" "$DESTDIR/usr/share/man" "$DESTDIR/usr/share/avahi"
    rm -f "$DESTDIR"/usr/lib/*.la "$DESTDIR"/usr/bin/avahi-dnsconfd "$DESTDIR/usr/lib/systemd/system/avahi-dnsconfd.service"
    install -D -m 644 "$RECIPE_DIR/jinx.conf" "$DESTDIR/usr/lib/systemd/system/avahi-daemon.service.d/jinx.conf"
}

jinx_check() {
    local needed
    needed="$(llvm-readelf -d "$DESTDIR/usr/bin/avahi-daemon")"
    [[ "$needed" == *libdbus-1* && "$needed" == *libdaemon* ]] || { echo 'avahi: the daemon is built without D-Bus' >&2; return 1; }
    [ -e "$DESTDIR/usr/lib/libavahi-client.so.3" ] || { echo 'avahi: no library for CUPS' >&2; return 1; }
    grep -q '^ExecStart=/usr/bin/avahi-daemon' "$DESTDIR/usr/lib/systemd/system/avahi-daemon.service" \
        || { echo 'avahi: its unit starts something else' >&2; return 1; }
}
