# shellcheck shell=bash
# nft, which gives the kernel the firewall's rules, and those of JinX: what comes from
# outside is refused, unless it is an answer.

RECIPE_SOURCE="nftables"
RECIPE_DEPENDS="glibc-runtime libmnl libnftnl"

jinx_build() {
    "$SRCDIR/configure" \
        --host="$TARGET_TRIPLE" \
        --prefix=/usr \
        --sysconfdir=/etc \
        --disable-static \
        --disable-man-doc \
        `# Large numbers by the copy that it carries; nothing else here needs GMP.` \
        --with-mini-gmp \
        --without-cli \
        --without-xtables \
        --without-json

    make -j"$JOBS"
    make DESTDIR="$DESTDIR" install
    jinx_merge_usr
    # Examples, and a unit that would read /etc/nftables.conf.
    rm -rf "$DESTDIR"/usr/lib/*.la "$DESTDIR/etc/nftables" "$DESTDIR/usr/share/nftables" "$DESTDIR/usr/share/doc" \
           "$DESTDIR/usr/lib/systemd/system/nftables.service"
    install -D -m 644 "$RECIPE_DIR/firewall.nft" "$DESTDIR/usr/share/jinx/firewall.nft"
    install -D -m 644 -t "$DESTDIR/usr/lib/systemd/system" "$RECIPE_DIR/jinx-firewall.service"
}

jinx_check() {
    local said
    said="$(QEMU_SET_ENV="LD_LIBRARY_PATH=$DESTDIR/usr/lib" "$QEMU" -L "$SYSROOT" "$DESTDIR/usr/bin/nft" --version)"
    [[ "$said" == *"nftables v$(jinx-fetch --version nftables)"* ]] || { echo "nftables: does not run: $said" >&2; return 1; }
}
