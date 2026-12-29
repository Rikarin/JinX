# shellcheck shell=bash
# shadow — login, passwd, and the user database tools.
#
# Its login asks PAM who someone is (jinx-system has the files that say how), and
# so a login on a console has a session of systemd's as one at the desktop has.
#
# The tools that change /etc/passwd are here for a rescue alone, and for building
# an image: /etc is read-only, and people's accounts are src/Accounts's.

RECIPE_SOURCE="shadow"
RECIPE_DEPENDS="glibc-runtime libxcrypt libcap linux-pam"

jinx_build() {
    "$SRCDIR/configure" \
        --host="$TARGET_TRIPLE" \
        --prefix=/usr \
        --bindir=/usr/bin \
        --sbindir=/usr/bin \
        --sysconfdir=/etc \
        --disable-static \
        --disable-nls \
        --enable-shadowgrp \
        --enable-subordinate-ids \
        --with-yescrypt \
        --with-sha-crypt \
        --with-libpam \
        `# Declined for the same reasons systemd declines them: not in the` \
        `# base image, and each one is a dependency and an attack surface.` \
        --without-selinux \
        --without-audit \
        --without-acl \
        --without-attr \
        --without-libbsd \
        --without-btrfs \
        --without-nscd \
        --without-sssd \
        --without-bcrypt \
        --without-skey \
        --without-tcb \
        `# su is systemd's job here (systemd-run --machine=/machinectl shell),` \
        `# and shadow's needs setuid — which an immutable image should carry` \
        `# only where there is no alternative.` \
        --without-su \
        `# Nothing here is setuid: an immutable image should carry a setuid` \
        `# binary only where there is no alternative, and there is one —` \
        `# password changes go through systemd or a privileged service.` \
        --disable-account-tools-setuid \
        `# /var/log/lastlog is a sparse file indexed by UID, which on a` \
        `# read-only root has nowhere to live and no reader to care.` \
        --disable-lastlog \
        --disable-man

    make -j"$JOBS"
    make DESTDIR="$DESTDIR" install
    # The release has the manual pages ready made, but goes into their folder only
    # to make them again from DocBook.
    make -C man DESTDIR="$DESTDIR" install-man

    rm -f "$DESTDIR"/usr/lib/*.la

    # Who may log in, and how, is said in /usr/lib/pam.d (jinx-system).
    rm -rf "$DESTDIR/etc/pam.d"

    # shadow installs the account tools into /usr/sbin whatever --sbindir says.
    jinx_merge_usr

    # login.defs as installed is tuned for a multi-user Unix from 1995. What
    # matters for JinX: yescrypt hashes, and a UID range that leaves room
    # below 1000 for the system users systemd's sysusers.d creates.
    install -d "$DESTDIR/etc"
    cat > "$DESTDIR/etc/login.defs" <<'EOF'
# JinX login.defs — see login.defs(5).
#
# Deliberately short: systemd owns the parts of this file that used to matter
# (utmp, the environment, resource limits), and shadow reads only what is left.

MAIL_DIR                /var/mail

# yescrypt is libxcrypt's default and the strongest option shadow can emit.
ENCRYPT_METHOD          YESCRYPT

# Room below 1000 for systemd's sysusers.d allocations.
UID_MIN                 1000
UID_MAX                 60000
GID_MIN                 1000
GID_MAX                 60000
SYS_UID_MIN             100
SYS_UID_MAX             999
SYS_GID_MIN             100
SYS_GID_MAX             999

# Home directories live on /data, which is the only writable filesystem.
CREATE_HOME             yes
UMASK                   022
HOME_MODE               0700

USERGROUPS_ENAB         yes

# Failed-login delay: enough to make a serial console brute force pointless,
# short enough not to punish a typo.
FAIL_DELAY              3
LOGIN_RETRIES           5
LOGIN_TIMEOUT           60
EOF
}

jinx_check() {
    local missing=''
    for required in login passwd useradd usermod groupadd chpasswd; do
        [ -x "$DESTDIR/usr/bin/$required" ] || missing="$missing $required"
    done
    [ -z "$missing" ] || { echo "shadow: missing$missing" >&2; return 1; }

    # Else login reads /etc/shadow by itself: it knows nobody who is on /data, and
    # gives no session.
    "$READELF" --dynamic "$DESTDIR/usr/bin/login" > "$BUILDDIR/needed"
    grep -q 'libpam.so.0' "$BUILDDIR/needed" \
        || { echo 'shadow: login does not ask PAM' >&2; return 1; }
}
