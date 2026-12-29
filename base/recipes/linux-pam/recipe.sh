# shellcheck shell=bash
# linux-pam — how a program asks who someone is, and gives them a session.
#
# login, systemd's user@.service and the login window ask by the name of a
# service, and a file of that name says which modules answer. Those files are
# the jinx-system recipe's, in /usr/lib/pam.d.

RECIPE_SOURCE="linux-pam"
RECIPE_DEPENDS="glibc-runtime libxcrypt"

jinx_build() {
    meson setup "$BUILDDIR" "$SRCDIR" \
        --cross-file "$MESON_CROSS" \
        --prefix=/usr \
        --libdir=lib \
        --sbindir=bin \
        --sysconfdir=/etc \
        --buildtype=release \
        -Dsecuredir=/usr/lib/security \
        `# Where a file is looked for that is not in /etc: all of ours.` \
        -Dvendordir=/usr/lib \
        -Di18n=disabled \
        -Ddocs=disabled \
        -Dexamples=false \
        -Dxtests=false \
        -Daudit=disabled \
        -Dselinux=disabled \
        -Deconf=disabled \
        -Dnis=disabled \
        -Dpam_userdb=disabled \
        -Delogind=disabled \
        -Dlogind=disabled \
        -Dpam_lastlog=disabled

    meson compile -C "$BUILDDIR" -j "$JOBS"
    DESTDIR="$DESTDIR" meson install -C "$BUILDDIR" --no-rebuild
    jinx_merge_usr

    # Nothing here is setuid, as in the shadow recipe. So pam_unix answers only
    # who may read the passwords, as login may, and not each program that asks.
    find "$DESTDIR" -type f -perm /6000 -exec chmod ug-s {} +
}

jinx_check() {
    local missing='' module setuid
    for required in usr/lib/libpam.so.0 usr/lib/libpam_misc.so.0 usr/include/security/pam_appl.h; do
        [ -e "$DESTDIR/$required" ] || missing="$missing $required"
    done
    for module in unix env deny permit nologin faildelay limits rootok succeed_if; do
        [ -e "$DESTDIR/usr/lib/security/pam_$module.so" ] || missing="$missing pam_$module"
    done
    [ -z "$missing" ] || { echo "linux-pam: missing$missing" >&2; return 1; }

    # Else every password is wrong, and only a login finds out.
    "$READELF" --dynamic "$DESTDIR/usr/lib/security/pam_unix.so" > "$BUILDDIR/needed"
    grep -q 'libcrypt.so.2' "$BUILDDIR/needed" \
        || { echo 'linux-pam: pam_unix cannot check a password: no libcrypt' >&2; return 1; }
    setuid="$(find "$DESTDIR" -type f -perm /6000)"
    [ -z "$setuid" ] || { echo "linux-pam: setuid: $setuid" >&2; return 1; }
}
