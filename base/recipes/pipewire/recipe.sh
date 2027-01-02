# shellcheck shell=bash
# PipeWire: every program's sound, to the card and from it.
#
# It runs for each desktop, as its user and in the audio group, which no account is in:
# any program could listen to the microphone otherwise. Programs speak to it as they do
# on other systems: through ALSA's `default`, PulseAudio's protocol, or its own.
#
# Everything is answered here. It looks for some forty libraries and takes what it
# finds.

RECIPE_SOURCE="pipewire"
RECIPE_DEPENDS="glibc-runtime alsa-lib dbus libudev systemd glib bluez sbc"

jinx_build() {
    # A script for this machine, out of the library for the other.
    cat > "$BUILDDIR.ini" <<EOF
[binaries]
gdbus-codegen = '$SYSROOT/usr/bin/gdbus-codegen'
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
        `# It would otherwise clone the session manager's newest state.` \
        -Dsession-managers=[] \
        \
        -Dspa-plugins=enabled \
        -Dalsa=enabled \
        -Dpipewire-alsa=enabled \
        -Daudioconvert=enabled \
        -Daudiomixer=enabled \
        -Dcontrol=enabled \
        -Dsupport=enabled \
        -Ddbus=enabled \
        -Dudev=enabled \
        -Dudevrulesdir=/usr/lib/udev/rules.d \
        -Dlibsystemd=enabled \
        \
        `# Units of ours start it, in the audio group; its own for a user have not` \
        `# that, and who logs in is not asked of logind for a card.` \
        -Dsystemd-user-service=disabled \
        -Dsystemd-system-service=disabled \
        -Dlogind=disabled \
        \
        `# Headphones by Bluetooth, for music and for calls. SBC is what all of them have;` \
        `# the better codecs are a library each, and some a license too.` \
        -Dbluez5=enabled \
        -Dbluez5-backend-hsp-native=enabled \
        -Dbluez5-backend-hfp-native=enabled \
        -Dbluez5-backend-native-mm=disabled \
        -Dbluez5-backend-ofono=disabled \
        -Dbluez5-backend-hsphfpd=disabled \
        -Dbluez5-codec-aptx=disabled \
        -Dbluez5-codec-ldac=disabled \
        -Dbluez5-codec-ldac-dec=disabled \
        -Dbluez5-codec-aac=disabled \
        -Dbluez5-codec-lc3plus=disabled \
        -Dbluez5-codec-opus=disabled \
        -Dbluez5-codec-lc3=disabled \
        -Dbluez5-codec-g722=disabled \
        -Dbluez5-plc-spandsp=disabled \
        \
        `# Cameras and the screen come with who asks for them.` \
        -Dlibcamera=disabled \
        -Dv4l2=disabled \
        -Dpipewire-v4l2=disabled \
        -Dvideoconvert=disabled \
        -Dvideotestsrc=disabled \
        -Dvulkan=disabled \
        -Dffmpeg=disabled \
        -Dpw-cat-ffmpeg=disabled \
        -Dsdl2=disabled \
        \
        `# Nothing here speaks JACK, or sends its sound to another computer.` \
        -Djack=disabled \
        -Dpipewire-jack=disabled \
        -Davahi=disabled \
        -Draop=disabled \
        -Droc=disabled \
        -Davb=disabled \
        -Dlibffado=disabled \
        \
        -Daudiotestsrc=disabled \
        -Dpw-cat=disabled \
        -Dsndfile=disabled \
        -Dlibpulse=disabled \
        -Dlibmysofa=disabled \
        -Dlibusb=disabled \
        -Dlibcanberra=disabled \
        -Dlv2=disabled \
        -Dopus=disabled \
        -Debur128=disabled \
        -Dfftw=disabled \
        -Donnxruntime=disabled \
        -Decho-cancel-webrtc=disabled \
        -Dcompress-offload=disabled \
        -Dreadline=disabled \
        -Dx11=disabled \
        -Dx11-xfixes=disabled \
        -Dgstreamer=disabled \
        -Dgstreamer-device-provider=disabled \
        -Dgsettings=disabled \
        -Dgsettings-pulse-schema=disabled \
        -Dflatpak=disabled \
        -Dsnap=disabled \
        -Dselinux=disabled \
        `# The limits are the units', and not every login's.` \
        -Dlegacy-rtkit=false \
        -Drlimits-install=false \
        -Dpam-defaults-install=false \
        -Ddocs=disabled \
        -Dman=disabled \
        -Dexamples=disabled \
        -Dtests=disabled \
        -Dinstalled_tests=disabled

    meson compile -C "$BUILDDIR" -j "$JOBS"
    DESTDIR="$DESTDIR" meson install -C "$BUILDDIR" --no-rebuild

    install -d "$DESTDIR/usr/lib/systemd/system"
    install -m 644 "$RECIPE_DIR/jinx-sound@.service" "$RECIPE_DIR/jinx-sound-pulse@.service" "$DESTDIR/usr/lib/systemd/system/"
    local for_whom
    for for_whom in pipewire pipewire-pulse; do
        install -D -m 644 "$RECIPE_DIR/jinx.conf" "$DESTDIR/usr/share/pipewire/$for_whom.conf.d/jinx.conf"
    done

    install -D -m 644 "$RECIPE_DIR/client.conf" "$DESTDIR/usr/share/pipewire/client.conf.d/jinx.conf"
    install -m 644 "$RECIPE_DIR/applications.conf" "$DESTDIR/usr/share/pipewire/pipewire.conf.d/applications.conf"

    # What a program opens with ALSA is this.
    install -d "$DESTDIR/etc/alsa/conf.d"
    local one
    for one in 50-pipewire.conf 99-pipewire-default.conf; do
        ln -sfn "/usr/share/alsa/alsa.conf.d/$one" "$DESTDIR/etc/alsa/conf.d/$one"
    done
}

jinx_check() {
    local missing=''
    for required in usr/bin/pipewire usr/bin/pw-dump usr/lib/libpipewire-0.3.so.0 \
                    usr/lib/alsa-lib/libasound_module_pcm_pipewire.so \
                    usr/lib/spa-0.2/alsa/libspa-alsa.so usr/lib/spa-0.2/bluez5/libspa-bluez5.so \
                    usr/lib/spa-0.2/bluez5/libspa-codec-bluez5-sbc.so usr/share/pipewire/pipewire.conf \
                    usr/share/pipewire/pipewire-pulse.conf \
                    usr/share/alsa/alsa.conf.d/99-pipewire-default.conf; do
        [ -e "$DESTDIR/$required" ] || missing="$missing $required"
    done
    [ -z "$missing" ] || { echo "pipewire: missing$missing" >&2; return 1; }
}
