# shellcheck shell=bash
# seatd — the display and the input devices, for the compositor.
#
# A compositor needs privileges it should not keep: open the DRM device, become
# DRM master, open every /dev/input/event*, and hand them all back when the
# user switches to another VT. On a conventional desktop, systemd-logind does
# this, and the compositor reaches it because pam_systemd registered a session
# at login.
#
# logind gives them to a process of the session. Ours is a unit of the system, as
# the shell is, so that no program of the user's can pass for it, and logind only
# knows that someone is logged in (jinx-session@.service). seatd is the daemon
# written for a compositor by itself: it owns the devices, and libseat's seatd
# backend talks to it over a socket. Membership of the `_seatd` group is the whole
# authorization model, which is honest about what it is: only the unit of the
# compositor is in it, and nobody's account.
#
# seatd gives each console its own client, so that several people have a desktop at
# a time and the one in front has the screen.

RECIPE_SOURCE="seatd"
RECIPE_DEPENDS="glibc-runtime systemd"

jinx_build() {
    meson setup "$BUILDDIR" "$SRCDIR" \
        --cross-file "$MESON_CROSS" \
        --prefix=/usr \
        --buildtype=release \
        -Dserver=enabled \
        -Dlibseat-seatd=enabled \
        -Dlibseat-logind=disabled \
        `# The built-in backend runs the seat logic inside the compositor and` \
        `# needs it to be root. The entire point of running a daemon is not` \
        `# doing that.` \
        -Dlibseat-builtin=disabled \
        -Dexamples=disabled \
        -Dman-pages=disabled

    meson compile -C "$BUILDDIR" -j "$JOBS"
    DESTDIR="$DESTDIR" meson install -C "$BUILDDIR" --no-rebuild

    jinx_merge_usr

    # Upstream ships no unit. This one is deliberately not socket-activated:
    # libseat connects, and a compositor that finds no seat does not retry, it
    # exits — so the daemon has to be up before the graphical target, not on
    # first contact.
    install -d "$DESTDIR/usr/lib/systemd/system"
    cat > "$DESTDIR/usr/lib/systemd/system/seatd.service" <<'EOF'
[Unit]
Description=Seat management daemon
Documentation=man:seatd(1)
After=systemd-udevd.service
Wants=systemd-udevd.service

[Service]
Type=simple
ExecStart=/usr/bin/seatd -g _seatd
Restart=always
RestartSec=1

[Install]
WantedBy=multi-user.target
EOF
    # The `_seatd` group itself is baked into /etc/group by the jinx-system
    # recipe rather than declared here as a sysusers.d fragment. /etc is
    # read-only on a running JinX, so systemd-sysusers has nowhere to write:
    # every identity this system has must exist before the image is sealed.
}

jinx_check() {
    local missing=''
    for required in usr/bin/seatd usr/lib/libseat.so.1 usr/lib/pkgconfig/libseat.pc; do
        [ -e "$DESTDIR/$required" ] || missing="$missing $required"
    done
    [ -z "$missing" ] || { echo "seatd: missing$missing" >&2; return 1; }
}
