# shellcheck shell=bash
# WirePlumber: which device a program's sound goes to, and what it may reach.
#
# PipeWire moves sound and decides nothing. This one has the rules: that headphones are
# used as they are plugged in, that each device has the volume it had, and that what an
# application which is closed in asks for is what it may have.

RECIPE_SOURCE="wireplumber"
RECIPE_DEPENDS="glibc-runtime glib lua pipewire systemd"

jinx_build() {
    # A script for this machine, out of the library for the other.
    cat > "$BUILDDIR.ini" <<EOF
[binaries]
glib-mkenums = '$SYSROOT/usr/bin/glib-mkenums'
glib-genmarshal = '$SYSROOT/usr/bin/glib-genmarshal'
EOF

    meson setup "$BUILDDIR" "$SRCDIR" \
        --cross-file "$MESON_CROSS" \
        --cross-file "$BUILDDIR.ini" \
        --native-file "$BUILDDIR.ini" \
        --prefix=/usr \
        --libdir=lib \
        --sysconfdir=/etc \
        --localstatedir=/var \
        --buildtype=release \
        -Dmodules=true \
        -Ddaemon=true \
        -Dtools=true \
        `# Otherwise it fetches one as it is configured.` \
        -Dsystem-lua=true \
        -Dsystem-lua-version=auto \
        -Dsystemd=enabled \
        -Delogind=disabled \
        `# As PipeWire: a unit of ours starts it.` \
        -Dsystemd-system-service=false \
        -Dsystemd-user-service=false \
        -Dintrospection=disabled \
        -Ddoc=disabled \
        -Dtests=false \
        -Ddbus-tests=false

    meson compile -C "$BUILDDIR" -j "$JOBS"
    DESTDIR="$DESTDIR" meson install -C "$BUILDDIR" --no-rebuild

    install -D -m 644 "$RECIPE_DIR/jinx-sound-rules@.service" "$DESTDIR/usr/lib/systemd/system/jinx-sound-rules@.service"
    install -D -m 644 "$RECIPE_DIR/jinx.conf" "$DESTDIR/usr/share/wireplumber/wireplumber.conf.d/jinx.conf"
}

jinx_check() {
    local missing=''
    for required in usr/bin/wireplumber usr/bin/wpctl usr/share/wireplumber/wireplumber.conf \
                    usr/lib/wireplumber-0.5/libwireplumber-module-lua-scripting.so; do
        [ -e "$DESTDIR/$required" ] || missing="$missing $required"
    done
    [ -z "$missing" ] || { echo "wireplumber: missing$missing" >&2; return 1; }
}
