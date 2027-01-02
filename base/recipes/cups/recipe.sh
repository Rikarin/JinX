# shellcheck shell=bash
# CUPS: prints, one thing after the other, and speaks to the printers.
#
# Only to those that need no driver, IPP Everywhere, which nearly all since 2010 are and
# which Avahi finds. There is no list of printers to set up: CUPS makes a queue as
# something is printed, and takes it away again. So nobody has anything to administer: it
# asks for no password, has no page in the browser and listens at its own socket alone.

RECIPE_SOURCE="cups"
RECIPE_DEPENDS="glibc-runtime zlib openssl dbus avahi systemd"

jinx_build() {
    jinx_freeze_autotools "$SRCDIR"
    # It is built in the place of its sources.
    cp -a "$SRCDIR/." "$BUILDDIR/"
    cd "$BUILDDIR"
    ./configure \
        --host="$TARGET_TRIPLE" \
        --prefix=/usr \
        --sbindir=/usr/bin \
        --libdir=/usr/lib \
        --sysconfdir=/etc \
        --localstatedir=/var \
        --with-rundir=/run/cups \
        --with-components=all \
        --with-tls=openssl \
        --with-dnssd=avahi \
        --with-ondemand=systemd \
        --with-systemd=/usr/lib/systemd/system \
        --with-dbusdir=/usr/share/dbus-1 \
        --with-cups-user=lp \
        --with-cups-group=lp \
        --with-system-groups=root \
        --with-languages=none \
        --with-cupsd-file-perm=0755 \
        --with-exe-file-perm=0755 \
        --with-rcdir=no \
        --with-xinetd=no \
        --with-printcap=no \
        --with-smfmanifestdir=no \
        --disable-pam \
        --disable-gssapi \
        --disable-libpaper \
        --disable-libusb \
        --disable-tcp-wrappers \
        --disable-acl \
        --disable-webif \
        --disable-raw-printing \
        --enable-relro \
        --enable-dbus \
        --enable-browsing

    make -j"$JOBS"
    make BUILDROOT="$DESTDIR" install

    # Its configuration is ours and is nowhere that it is changed. What would set up a
    # queue that stays, offers printers to others or tries a printer is left out.
    rm -rf "${DESTDIR:?}/etc" "${DESTDIR:?}/var" "${DESTDIR:?}/run" \
        "${DESTDIR:?}/usr/share/man" "${DESTDIR:?}/usr/share/doc" "${DESTDIR:?}/usr/share/applications" \
        "${DESTDIR:?}/usr/share/icons" "${DESTDIR:?}/usr/share/locale" \
        "${DESTDIR:?}"/usr/share/cups/{www,templates,model,ppdc,drv,examples,ipptool} \
        "${DESTDIR:?}"/usr/lib/cups/{cgi-bin,driver,command,monitor}
    rm -f "${DESTDIR:?}"/usr/lib/cups/daemon/{cups-deviced,cups-driverd,cups-lpd} \
        "${DESTDIR:?}"/usr/lib/cups/filter/{commandtops,pstops,rastertoepson,rastertohp,rastertolabel} \
        "${DESTDIR:?}"/usr/lib/cups/notifier/{mailto,rss}
    rm -f "${DESTDIR:?}"/usr/bin/{cupsaccept,cupsctl,cupsdisable,cupsenable,cupsfilter,cupsreject,cupstestppd,ippeveprinter,ipptool,lpadmin,lpc,lpinfo,lpmove,ppdc,ppdhtml,ppdi,ppdmerge,ppdpo} \
        "${DESTDIR:?}"/usr/lib/cups/backend/{lpd,snmp,socket,usb,serial,parallel,scsi} \
        "${DESTDIR:?}"/usr/lib/systemd/system/{cups.path,cups-lpd.socket,cups-lpd@.service}
    # Nor does it look for the filters that are not there.
    sed -i '/pstops$/d' "$DESTDIR/usr/share/cups/mime/mime.convs"
    install -D -m 644 -t "$DESTDIR/usr/share/jinx/cups" "$RECIPE_DIR"/jinx/cups{d,-files}.conf
    install -D -m 644 "$RECIPE_DIR/jinx/service.conf" "$DESTDIR/usr/lib/systemd/system/cups.service.d/jinx.conf"
    install -D -m 644 "$RECIPE_DIR/jinx/tmpfiles.conf" "$DESTDIR/usr/lib/tmpfiles.d/cups.conf"
    install -D -m 644 "$RECIPE_DIR/jinx/socket.conf" "$DESTDIR/usr/lib/systemd/system/cups.socket.d/jinx.conf"
}

jinx_check() {
    local needed
    needed="$(llvm-readelf -d "$DESTDIR/usr/lib/libcups.so.2")"
    [[ "$needed" == *libavahi-client* && "$needed" == *libssl* ]] || { echo 'cups: it finds no printers, or speaks to none safely' >&2; return 1; }
    [ -x "$DESTDIR/usr/lib/cups/backend/ipp" ] && [ -e "$DESTDIR/usr/lib/cups/backend/ipps" ] || { echo 'cups: nothing speaks IPP' >&2; return 1; }
    # What it starts each filter by.
    [ -x "$DESTDIR/usr/lib/cups/daemon/cups-exec" ] || { echo 'cups: it cannot start a filter' >&2; return 1; }
    grep -q '^ExecStart=/usr/bin/cupsd' "$DESTDIR/usr/lib/systemd/system/cups.service.d/jinx.conf" || return 1
}
