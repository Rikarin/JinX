# shellcheck shell=bash
# BlueZ: Bluetooth. It finds devices, pairs them and keeps their keys; keyboards and
# pointers it hands to the kernel, and headphones to PipeWire. The radio is the kernel's.

RECIPE_SOURCE="bluez"
RECIPE_DEPENDS="glibc-runtime glib dbus libudev systemd"

jinx_build() {
    # A function that gives a pointer gives `false` in this release, which C23 refuses:
    # `ac_cv_prog_cc_c23` keeps configure from choosing that.
    #
    # Hands-free is there although PipeWire does that: without it this release does not
    # compile, and with it nothing is done unless experimental interfaces are on.
    ac_cv_prog_cc_c23=no "$SRCDIR/configure" \
        --host="$TARGET_TRIPLE" \
        --prefix=/usr \
        --libdir=/usr/lib \
        --libexecdir=/usr/lib \
        --sysconfdir=/etc \
        --localstatedir=/var \
        --with-dbusconfdir=/usr/share \
        --with-dbussystembusdir=/usr/share/dbus-1/system-services \
        --with-udevdir=/usr/lib/udev \
        --with-systemdsystemunitdir=/usr/lib/systemd/system \
        --with-systemduserunitdir=/usr/lib/systemd/user \
        `# PipeWire is compiled with it.` \
        --enable-library \
        --enable-datafiles \
        --enable-systemd \
        --enable-udev \
        --enable-hid \
        --enable-hog \
        --enable-a2dp \
        --enable-avrcp \
        --enable-hfp \
        `# Sound over Bluetooth LE has other codecs, which PipeWire is without.` \
        --disable-bap \
        --disable-bass \
        --disable-mcp \
        --disable-ccp \
        --disable-vcp \
        --disable-micp \
        --disable-csip \
        --disable-tmap \
        --disable-gmap \
        --disable-asha \
        --disable-network \
        `# jinx-bluetooth is what people ask, and bluetoothctl would need readline.` \
        --disable-client \
        --disable-tools \
        --disable-monitor \
        --disable-obex \
        --disable-cups \
        --disable-mesh \
        --disable-midi \
        --disable-hid2hci \
        --disable-manpages \
        --disable-testing

    make -j"$JOBS"
    make DESTDIR="$DESTDIR" install
    install -D -m 644 "$RECIPE_DIR/main.conf" "$DESTDIR/etc/bluetooth/main.conf"

    # It runs where there is a radio, and is not started by who asks for it.
    rm "$DESTDIR/usr/share/dbus-1/system-services/org.bluez.service"

    # Whoever is its agent answers for the user as something is paired: a program that runs
    # as the user may not.
    local policy="$DESTDIR/usr/share/dbus-1/system.d/bluetooth.conf"
    sed -i '/<policy context="default">/,/<\/policy>/s|^\( *\)<allow send_destination="org.bluez"/>|&\n\1<deny send_destination="org.bluez" send_interface="org.bluez.AgentManager1"/>|' "$policy"
    [ "$(grep -c '<deny ' "$policy")" = 1 ] || { echo 'bluez: its policy is another by now' >&2; return 1; }
}

jinx_check() {
    local said required
    for required in usr/lib/bluetooth/bluetoothd usr/lib/systemd/system/bluetooth.service \
                    usr/share/dbus-1/system.d/bluetooth.conf usr/lib/libbluetooth.so.3; do
        [ -e "$DESTDIR/$required" ] || { echo "bluez: $required missing" >&2; return 1; }
    done
    said="$("$QEMU" -L "$SYSROOT" "$DESTDIR/usr/lib/bluetooth/bluetoothd" --version)"
    [ "$said" = "$(jinx-fetch --version bluez)" ] || { echo "bluez: does not run: $said" >&2; return 1; }
}
