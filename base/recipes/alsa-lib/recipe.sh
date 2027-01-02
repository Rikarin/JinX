# shellcheck shell=bash
# alsa-lib: the sound cards, as programs know them on Linux.
#
# PipeWire opens the hardware through it, and by the profiles of alsa-ucm-conf where a
# card has more than one way out. Nobody else does: the devices are the audio group's,
# which is PipeWire's unit alone. For what a program opens here, `default` is PipeWire
# (the pipewire recipe's plugin), and so Platform's audio-alsa plays and records by it.

RECIPE_SOURCE="alsa-lib"
RECIPE_DEPENDS="glibc-runtime"
RECIPE_EXTRA_SOURCES="alsa-ucm-conf"

jinx_build() {
    "$SRCDIR/configure" \
        --host="$TARGET_TRIPLE" \
        --prefix=/usr \
        --disable-static \
        --with-configdir=/usr/share/alsa \
        --with-plugindir=/usr/lib/alsa-lib \
        --disable-python \
        --disable-topology \
        --disable-old-symbols \
        --without-debug

    make -j"$JOBS"
    make DESTDIR="$DESTDIR" install
    rm -f "$DESTDIR"/usr/lib/*.la

    # How the inputs and outputs of a card belong together: data, by the same people.
    local ucm
    ucm="$(mktemp -d)"
    jinx-fetch alsa-ucm-conf "$ucm/ucm.tar.bz2"
    tar -C "$ucm" -xf "$ucm/ucm.tar.bz2" --strip-components=1
    cp -R "$ucm/ucm2" "$DESTDIR/usr/share/alsa/"
}

jinx_check() {
    local missing=''
    for required in usr/lib/libasound.so.2 usr/share/alsa/alsa.conf usr/share/alsa/ucm2/ucm.conf; do
        [ -e "$DESTDIR/$required" ] || missing="$missing $required"
    done
    [ -z "$missing" ] || { echo "alsa-lib: missing$missing" >&2; return 1; }
}
