# shellcheck shell=bash
# The distribution itself: identity, accounts, and the configuration that makes
# the assembled binaries into a system that boots.
#
# Everything here follows from one decision — the root filesystem is read-only.
# That is what the A/B image model requires, and it has consequences that are
# easy to discover the hard way at 3am on a serial console:
#
#   * Users cannot be created at first boot, because /etc cannot be written.
#     They are baked in below. systemd-sysusers still runs; it finds everything
#     already present and exits without writing, which is why the accounts here
#     must match the sysusers.d files the components ship.
#
#   * /var, /home and friends cannot live on the root filesystem. They are
#     symlinks onto /data, the one writable partition, and systemd-tmpfiles
#     populates them on first boot.
#
#   * /etc/machine-id is shipped uninitialized. systemd's documented behavior
#     on a read-only /etc is to mount a tmpfs over it, so the ID is transient
#     until Phase 7 gives the image an installer that can seed one.

RECIPE_SOURCE=""          # synthetic: this is JinX's own content
RECIPE_DEPENDS="glibc-runtime systemd shadow bash dash coreutils util-linux zsh tzdata"

# Nothing links against configuration, and the layout below actively disagrees
# with the sysroot's: /var here is a symlink onto the writable partition, while
# the sysroot has a real /var that other recipes install into.
RECIPE_ROOTFS_ONLY=1

# Bumped by hand; there is no release engineering yet (Phase 8).
JINX_VERSION='0.1.0'
JINX_VERSION_ID='0.1'
JINX_CODENAME='Bootstrap'

# The default root password for a development image.
#
# It is deliberately a constant rather than a random value: the image is
# reproducible, and an unpredictable password in an image nobody can log into
# is worse than a well-known one in an image that is only ever booted in a VM.
# An image for people has neither this nor the account below: see
# image/scripts/no-preset.sh.
JINX_ROOT_PASSWORD="${JINX_ROOT_PASSWORD:-jinx}"

# The account for developing and for the tests: an image whose only account is root
# would leave the login shell untestable — root deliberately keeps bash.
JINX_USER='jinx'
JINX_USER_UID=1000
JINX_USER_PASSWORD="${JINX_USER_PASSWORD:-jinx}"

jinx_build() {
    install -d "$DESTDIR"/etc "$DESTDIR"/usr/lib "$DESTDIR"/usr/share

    _identity
    _accounts
    _logins
    _filesystems
    _console
    _session_environment
    _zsh
    _units
}

# --- Who this system says it is --------------------------------------------
_identity() {
    # The canonical copy lives in /usr/lib: it belongs to the image, not to the
    # configuration, and on a system with a writable /etc that distinction is
    # what lets an update replace it.
    cat > "$DESTDIR/usr/lib/os-release" <<EOF
NAME="JinX"
ID=jinx
PRETTY_NAME="JinX $JINX_VERSION ($JINX_CODENAME)"
VERSION="$JINX_VERSION ($JINX_CODENAME)"
VERSION_ID=$JINX_VERSION_ID
VERSION_CODENAME=${JINX_CODENAME// /-}
ANSI_COLOR="1;36"
HOME_URL="https://github.com/Rikarin/JinX"
SUPPORT_END=
IMAGE_ID=jinx
IMAGE_VERSION=$JINX_VERSION
ARCHITECTURE=$JINX_ARCH
EOF
    ln -sfn ../usr/lib/os-release "$DESTDIR/etc/os-release"

    printf 'jinx\n' > "$DESTDIR/etc/hostname"

    cat > "$DESTDIR/etc/hosts" <<'EOF'
127.0.0.1   localhost
::1         localhost ip6-localhost ip6-loopback
127.0.1.1   jinx
EOF

    # agetty prints this above the login prompt. \r is the kernel release and
    # \l the tty — enough to tell two serial consoles apart, and the first
    # confirmation that the image booted the kernel it was built with.
    cat > "$DESTDIR/etc/issue" <<'EOF'
JinX \r \m (\l)

EOF

    # Shipped uninitialized on purpose — see the header comment.
    : > "$DESTDIR/etc/machine-id"
}

# --- Accounts ---------------------------------------------------------------
_accounts() {
    # UIDs and GIDs are fixed values, not "whatever useradd picked", because
    # two JinX images of the same version must be byte-identical and because
    # /data survives an A/B update that replaces everything else. A file owned
    # by GID 6 has to still mean `disk` after the update.
    # root's shell is bash, not zsh, and that is the whole rescue story: when a
    # broken zsh or /etc/zshrc is what keeps people from logging in, the
    # account you use to fix it must not go through either.
    cat > "$DESTDIR/etc/passwd" <<EOF
root:x:0:0:root:/root:/usr/bin/bash
daemon:x:1:1:daemon:/usr/sbin:/usr/bin/false
bin:x:2:2:bin:/bin:/usr/bin/false
sys:x:3:3:sys:/dev:/usr/bin/false
lp:x:7:7:CUPS:/nonexistent:/usr/bin/false
messagebus:x:18:18:D-Bus Message Bus:/nonexistent:/usr/bin/false
jinx-system-info:x:30:30:JinX system information:/nonexistent:/usr/bin/false
systemd-coredump:x:31:31:systemd Core Dumper:/nonexistent:/usr/bin/false
jinx-crash-reports:x:32:32:JinX crash reports:/nonexistent:/usr/bin/false
jinx-login-window:x:34:34:JinX login window:/var/lib/jinx-shell/34:/usr/bin/false
systemd-network:x:35:35:systemd Network Management:/nonexistent:/usr/bin/false
systemd-resolve:x:36:36:systemd Resolver:/nonexistent:/usr/bin/false
avahi:x:37:37:Avahi:/nonexistent:/usr/bin/false
$JINX_USER:x:$JINX_USER_UID:$JINX_USER_UID:JinX User:/home/$JINX_USER:/usr/bin/zsh
nobody:x:65534:65534:Nobody:/:/usr/bin/false
EOF

    # The device groups are the ones udev's shipped rules chown nodes to. A
    # missing one is not fatal, it just makes udev log an error for every
    # matching device — which on a graphical system is every boot.
    #
    # _seatd is the entire authorization model for the display: seatd runs as
    # root, owns the DRM device and every input device, and hands them out to
    # whoever can talk to its socket — which is this group and nothing else.
    # The compositor's unit is in it, and that is why the compositor is not root;
    # no account is, or any program of theirs could watch what is typed. In the
    # same way only the shell's unit is in jinx-power, which restarts and shuts down.
    cat > "$DESTDIR/etc/group" <<EOF
root:x:0:
daemon:x:1:
bin:x:2:
sys:x:3:
adm:x:4:
tty:x:5:
disk:x:6:
lp:x:7:
mem:x:8:
kmem:x:9:
wheel:x:10:$JINX_USER
cdrom:x:11:
dialout:x:12:
tape:x:13:
audio:x:14:
video:x:15:
render:x:16:
input:x:17:
messagebus:x:18:
kvm:x:19:
sgx:x:20:
systemd-journal:x:21:$JINX_USER
_seatd:x:22:
jinx-system-info:x:30:
systemd-coredump:x:31:
jinx-crash-reports:x:32:
jinx-power:x:33:
jinx-login-window:x:34:
systemd-network:x:35:
systemd-resolve:x:36:
avahi:x:37:
users:x:100:
$JINX_USER:x:$JINX_USER_UID:
nogroup:x:65534:
EOF

    # Password hashing happens on the build machine, so the hash is computed
    # with the *host's* crypt implementation rather than the one being built.
    # SHA-512 rather than login.defs' yescrypt default for exactly that reason:
    # it is the strongest method both sides are guaranteed to agree on. Only
    # the salt is fixed, so the image stays reproducible.
    local root_hash user_hash
    root_hash="$(openssl passwd -6 -salt jinxdev "$JINX_ROOT_PASSWORD")"
    user_hash="$(openssl passwd -6 -salt jinxusr "$JINX_USER_PASSWORD")"
    [ -n "$root_hash" ] && [ -n "$user_hash" ] \
        || { echo 'jinx-system: could not hash the default passwords' >&2; return 1; }

    # Field 3 is "days since epoch of last change". A literal 0 would mean
    # 1970, which shadow reads as "expired"; 20000 is a date safely in the past
    # that is not the epoch, and it keeps the file byte-identical between builds.
    {
        printf 'root:%s:20000:0:99999:7:::\n' "$root_hash"
        printf 'daemon:!*:20000::::::\n'
        printf 'bin:!*:20000::::::\n'
        printf 'sys:!*:20000::::::\n'
        printf 'messagebus:!*:20000::::::\n'
        printf 'jinx-system-info:!*:20000::::::\n'
        printf 'systemd-coredump:!*:20000::::::\n'
        printf 'jinx-crash-reports:!*:20000::::::\n'
        printf 'jinx-login-window:!*:20000::::::\n'
        printf '%s:%s:20000:0:99999:7:::\n' "$JINX_USER" "$user_hash"
        printf 'nobody:!*:20000::::::\n'
    } > "$DESTDIR/etc/shadow"
    chmod 600 "$DESTDIR/etc/shadow"

    awk -F: '{ printf "%s:!::\n", $1 }' "$DESTDIR/etc/group" > "$DESTDIR/etc/gshadow"
    chmod 600 "$DESTDIR/etc/gshadow"

    # The user's home directory, shipped rather than created at first boot.
    #
    # tmpfiles.d can create it and does — but only once /data is mounted and
    # sysinit has run, and a home directory that appears slightly later than
    # the first login prompt is a login that fails with "Unable to cd". So it
    # is built here instead: /home does not exist in the rootfs yet, so this
    # lands in the driver's factory image and is seeded into /data when the
    # disk image is assembled. The tmpfiles rule stays as the answer for a
    # /data that has been wiped.
    install -d -m 0700 -o "$JINX_USER_UID" -g "$JINX_USER_UID" \
        "$DESTDIR/home/$JINX_USER"

    # chsh and anything else that validates a login shell reads this. zsh is
    # first because it is the default; the POSIX shells stay because /bin/sh
    # scripting and the rescue path both depend on them.
    cat > "$DESTDIR/etc/shells" <<'EOF'
/bin/zsh
/usr/bin/zsh
/bin/sh
/usr/bin/sh
/usr/bin/dash
/usr/bin/bash
EOF
}

# --- Filesystems ------------------------------------------------------------
_filesystems() {
    # The mutable half of the system — /var, /home, /root and /Applications as
    # symlinks onto /data — is not created here. It is the stage driver's,
    # because recipes install into /var and the relocation that follows from
    # that can only happen once every recipe has run. See build-base.sh.

    # PARTLABEL rather than UUID: the labels are a property of the partition
    # layout, which is JinX's own (see image/), while UUIDs are generated per
    # image. udev resolves these; the kernel gets the root device by PARTUUID
    # on the command line instead, because udev is not running yet at that point.
    # ⚠ /data is Btrfs, and the five lines below are the half of that change
    # image assembly cannot write for itself. image/scripts/build-image.sh
    # refuses to assemble an image whose rootfs fstab disagrees with it, and
    # prints exactly this block when it does — a filesystem type in fstab is
    # not advisory, mount will not guess, and a /data that does not mount is a
    # /var that does not exist, which is a boot that reads as a page of systemd
    # dependency failures on a serial console. The full argument for each
    # option is in image/README.md § Mount options; the short version:
    #
    #   compress=zstd:1  trinix2 docs/plan/10 asked for transparent compression. Level
    #                    1 because the levels above it buy a few percent for
    #                    CPU spent on every write, and `compress` rather than
    #                    `compress-force` so a directory of JPEGs is left alone.
    #   noatime          not the usual micro-optimization. On a snapshotted
    #                    filesystem an atime update copies metadata and
    #                    unshares a block from every snapshot holding it — with
    #                    relatime, *reading* a file grows the backup.
    #   discard=async    nothing else trims this disk: there is no fstrim.timer
    #                    in the base set. Async keeps the discards off the
    #                    commit path. A harmless no-op on a VM's virtio-blk.
    #   subvolid=5       /data is the *top level*, not @home. That is what
    #                    gives Rewind a path to every subvolume and to
    #                    .snapshots without a second mount namespace.
    #
    # The subvol= names are the ones mkfs.btrfs --subvol creates in
    # build-image.sh, and the mount points under /data are plain directories in
    # the top level that the same script stages. Order matters only to a reader
    # — systemd's fstab-generator orders a nested mount after its parent by
    # path — but the parent is written first anyway.
    #
    # ⚠ The last field is 0, not the 2 the ext4 line carried. Btrfs has no
    # boot-time consistency check to run: fsck.btrfs exists solely so that an
    # fstab which asks for one does not fail, and it is a stub that prints a
    # note and exits 0. Asking for pass 2 here would pull in a systemd-fsck@
    # unit to run a program whose entire purpose is to do nothing.
    cat > "$DESTDIR/etc/fstab" <<'EOF'
# <device>              <mount>            <type>  <options>                                                    <dump> <fsck>
#
# The root filesystem is mounted by the kernel from root= on the command line
# and is deliberately absent here: which of the two slots is root changes with
# every A/B update, and fstab is part of the image being updated.
PARTLABEL=jinx-data   /data              btrfs   rw,noatime,compress=zstd:1,discard=async,subvolid=5           0 0
PARTLABEL=jinx-data   /data/home         btrfs   rw,noatime,compress=zstd:1,discard=async,subvol=/@home        0 0
PARTLABEL=jinx-data   /data/Applications btrfs   rw,noatime,compress=zstd:1,discard=async,subvol=/@apps        0 0
PARTLABEL=jinx-data   /data/var          btrfs   rw,noatime,compress=zstd:1,discard=async,subvol=/@var         0 0
PARTLABEL=jinx-esp    /boot              vfat    ro,noatime,umask=0077,nofail                                 0 2
tmpfs                   /tmp               tmpfs   rw,nosuid,nodev,mode=1777,size=50%                           0 0
# Folders for what jinx-disks mounts, and nothing else.
tmpfs                   /Volumes           tmpfs   rw,nosuid,nodev,noexec,mode=0755,size=1m                     0 0
EOF
    install -d "$DESTDIR/Volumes"

    # Names are asked of systemd-resolved, on this computer.
    ln -sfn ../run/systemd/resolve/stub-resolv.conf "$DESTDIR/etc/resolv.conf"

    # /etc/mtab has been "the kernel's view of what is mounted" rather than a
    # file for two decades, and enough tools still open it by name that its
    # absence is worth more than the one line it costs. It cannot be created at
    # boot here, because /etc is read-only.
    ln -sfn ../proc/self/mounts "$DESTDIR/etc/mtab"

    # The time zone is the user's, so the link that says which is on /data.
    # Until one is set there is none, which everything takes for UTC.
    ln -sfn ../var/lib/jinx/localtime "$DESTDIR/etc/localtime"
    install -d "$DESTDIR/usr/lib/systemd/system/systemd-timedated.service.d"
    cat > "$DESTDIR/usr/lib/systemd/system/systemd-timedated.service.d/jinx.conf" <<'EOF'
[Service]
Environment=SYSTEMD_ETC_LOCALTIME=/var/lib/jinx/localtime
StateDirectory=jinx
EOF
}

# --- Console and shell environment -----------------------------------------
_console() {
    # dash and bash read this for login shells, and zsh through /etc/zprofile
    # (see _zsh), so the environment is set in one place for all three.
    cat > "$DESTDIR/etc/profile" <<'EOF'
# System-wide environment for POSIX login shells.

export PATH=/usr/bin
export LANG=C.UTF-8

# The terminfo database is trimmed to the terminals a JinX system can
# actually meet (see base/recipes/ncurses); fall back rather than misbehave.
case "${TERM:-}" in
    ''|unknown) export TERM=linux ;;
esac

umask 022

# Components drop their environment here rather than editing this file: a
# recipe that owns a variable should own the file that sets it.
for _profile in /etc/profile.d/*.sh; do
    [ -r "$_profile" ] && . "$_profile"
done
unset _profile

if [ "$(id -u)" = 0 ]; then
    PS1='\u@\h:\w# '
else
    PS1='\u@\h:\w$ '
fi
export PS1
EOF
}

# --- Who may log in, and what a login is -----------------------------------
_logins() {
    # People's accounts are on /data, since /etc cannot be written: jinx-accounts
    # keeps them, and nss-systemd finds them here.
    ln -sfn /var/lib/jinx-accounts "$DESTDIR/etc/userdb"

    install -d "$DESTDIR/usr/lib/pam.d"
    # pam_unix asks for an account wherever nsswitch.conf says, so it does for
    # both kinds, and refuses an empty password. pam_systemd tells logind, which
    # makes the session, its folder in /run and the user's own systemd. It is
    # optional, so that root can log in to repair a system where logind does not run.
    cat > "$DESTDIR/usr/lib/pam.d/login" <<'EOF'
auth      required  pam_unix.so
account   required  pam_nologin.so
account   required  pam_unix.so
password  required  pam_deny.so
session   required  pam_loginuid.so
session   optional  pam_keyinit.so force revoke
session   required  pam_unix.so
session   optional  pam_systemd.so
EOF

    # A program without a file of its own lets nobody in.
    cat > "$DESTDIR/usr/lib/pam.d/other" <<'EOF'
auth      required  pam_deny.so
account   required  pam_deny.so
password  required  pam_deny.so
session   required  pam_deny.so
EOF
}

# --- The session a login inherits -------------------------------------------
_session_environment() {
    # Why this file exists: a login has its runtime directory from pam_systemd,
    # but not the display. The desktop is no login yet (#25), so its variables
    # are not in the session of who logs in on a console.
    #
    # Without this, `open /Applications/Something.app` from a shell fails with
    # no display to connect to, on a system where the display is right there.
    #
    # ⚠ Nothing is invented. The variable is set only if the thing it names
    # exists, so a text-only boot leaves it unset and an application that
    # needs a display says so rather than hanging on a socket that was never
    # there.
    install -d "$DESTDIR/etc/profile.d"
    cat > "$DESTDIR/etc/profile.d/jinx-session.sh" <<'EOF'
# The graphical session, for a login shell that is in one.

# The socket rather than a fixed name: the compositor takes wayland-0 when it
# is free and the next one when it is not, and a login that assumed the first
# would be talking to nothing on the second compositor of the day.
if [ -z "${WAYLAND_DISPLAY:-}" ] && [ -n "${XDG_RUNTIME_DIR:-}" ]; then
    for _jinx_socket in "$XDG_RUNTIME_DIR"/wayland-*; do
        case "$_jinx_socket" in
            *.lock) continue ;;
        esac

        if [ -S "$_jinx_socket" ]; then
            WAYLAND_DISPLAY="${_jinx_socket##*/}"
            export WAYLAND_DISPLAY
            break
        fi
    done
    unset _jinx_socket
fi

# Programs of GTK, Firefox among them, choose files in the system's dialog and not in
# one of their own. src/Sandbox tells those the same that are closed in.
if [ -n "${WAYLAND_DISPLAY:-}" ]; then
    export GTK_USE_PORTAL=1 GDK_DEBUG=portals
fi
EOF
    chmod 644 "$DESTDIR/etc/profile.d/jinx-session.sh"
}

# --- The interactive shell --------------------------------------------------
_zsh() {
    # zsh does not read /etc/profile by itself. Sourced under sh emulation, so
    # that the POSIX files in /etc/profile.d are read as what they are.
    cat > "$DESTDIR/etc/zprofile" <<'EOF'
# System-wide environment for zsh login shells: the same as every other shell's.
emulate sh -c '. /etc/profile'
EOF

    install -m 644 "$RECIPE_DIR/zsh/zshrc" "$DESTDIR/etc/zshrc"
    install -D -m 644 -t "$DESTDIR/usr/share/zsh/site-functions" "$RECIPE_DIR/zsh/_jinx_not_found"
}

# --- What starts at boot ----------------------------------------------------
_units() {
    install -d "$DESTDIR/etc/systemd/system" \
               "$DESTDIR/etc/systemd/system/getty.target.wants" \
               "$DESTDIR/etc/systemd/system/multi-user.target.wants" \
               "$DESTDIR/etc/systemd/system/graphical.target.wants"

    # A read-only /etc means `systemctl enable` can never run on the target, so
    # every enablement symlink is made here. These are the same symlinks
    # `systemctl preset-all` would produce, written by hand because there is no
    # point at which the image is writable and running.
    ln -sfn /usr/lib/systemd/system/graphical.target "$DESTDIR/etc/systemd/system/default.target"
    # The login window, and from it everyone's desktop.
    ln -sfn /usr/lib/systemd/system/jinx-login.service \
            "$DESTDIR/etc/systemd/system/graphical.target.wants/jinx-login.service"
    # The user's own systemd, which has the session's bus and its services. A
    # login starts it.
    install -D -m 644 "$RECIPE_DIR/user@.service.conf" \
                      "$DESTDIR/usr/lib/systemd/system/user@.service.d/jinx.conf"
    # logind puts a login on each console that comes to the front and is empty. Those
    # are for desktops here, and the one for text is below.
    install -D -m 644 "$RECIPE_DIR/logind.conf" "$DESTDIR/usr/lib/systemd/logind.conf.d/jinx.conf"
    install -d "$DESTDIR/etc/systemd/user/default.target.wants"
    for unit in jinx-settings jinx-beacon; do
        ln -sfn "/usr/lib/systemd/user/$unit.service" \
                "$DESTDIR/etc/systemd/user/default.target.wants/$unit.service"
    done
    # How an application is opened, how it asks for a file and how to print, and how
    # the user is told that one crashed.
    for unit in jinx-open jinx-picker jinx-print-panel jinx-crashed; do
        ln -sfn "/usr/lib/systemd/system/$unit.socket" \
                "$DESTDIR/etc/systemd/system/graphical.target.wants/$unit.socket"
    done

    ln -sfn /usr/lib/systemd/system/jinx-crash-reports.service \
            "$DESTDIR/etc/systemd/system/graphical.target.wants/jinx-crash-reports.service"

    # The bar under the logo, as early as can be.
    install -d "$DESTDIR/etc/systemd/system/sysinit.target.wants"
    ln -sfn /usr/lib/systemd/system/jinx-splash.service \
            "$DESTDIR/etc/systemd/system/sysinit.target.wants/jinx-splash.service"

    # What the system's menu restarts, shuts down and sleeps with.
    for verb in reboot poweroff suspend; do
        ln -sfn /usr/lib/systemd/system/jinx-power@.socket \
                "$DESTDIR/etc/systemd/system/graphical.target.wants/jinx-power@$verb.socket"
    done

    # The virtual console, on tty2 rather than tty1. tty1 is where the
    # compositor draws, and seatd binds a session to whichever VT is active —
    # which at boot is tty1. A getty there would be writing text into the
    # framebuffer the compositor is composing into, and both would be right.
    #
    # The *serial* console is not enabled here: systemd's getty generator reads
    # console= from the kernel command line and instantiates serial-getty@ for
    # whatever it finds, which is what makes one image work on ttyAMA0 (arm64
    # virt) and ttyS0 (x86_64) without knowing which it booted on.
    ln -sfn /usr/lib/systemd/system/getty@.service \
            "$DESTDIR/etc/systemd/system/getty.target.wants/getty@tty2.service"

    # The network, and what keeps others out of this computer, which is there first.
    for unit in systemd-networkd systemd-resolved iwd jinx-firewall jinx-network-prepare jinx-nearby-prepare avahi-daemon jinx-disks; do
        ln -sfn "/usr/lib/systemd/system/$unit.service" \
                "$DESTDIR/etc/systemd/system/multi-user.target.wants/$unit.service"
    done

    # What prints, which starts as something is printed.
    install -d "$DESTDIR/etc/systemd/system/sockets.target.wants"
    ln -sfn /usr/lib/systemd/system/cups.socket \
            "$DESTDIR/etc/systemd/system/sockets.target.wants/cups.socket"

    # Bluetooth, where udev finds a radio for it: a keyboard that is paired types at the
    # login window already.
    install -d "$DESTDIR/etc/systemd/system/bluetooth.target.wants"
    for unit in bluetooth jinx-bluetooth; do
        ln -sfn "/usr/lib/systemd/system/$unit.service" \
                "$DESTDIR/etc/systemd/system/bluetooth.target.wants/$unit.service"
    done

    # seatd, which is how the compositor gets the display and the keyboard
    # without being root. In multi-user rather than graphical.target.wants so
    # that a text boot still has a working seat for anything that wants one.
    ln -sfn /usr/lib/systemd/system/seatd.service \
            "$DESTDIR/etc/systemd/system/multi-user.target.wants/seatd.service"

    # The dynamic linker cache is a /etc/ld.so.cache that cannot be written and
    # would buy nothing if it could: every shared library in the image is in
    # /usr/lib, which the loader searches by default, and the set of libraries
    # cannot change without replacing the whole image. glibc's ldconfig is not
    # even shipped (see the glibc-runtime recipe), so left alone this unit
    # fails on every boot for a cache nothing is waiting for.
    ln -sfn /dev/null "$DESTDIR/etc/systemd/system/ldconfig.service"

    # systemd-boot's random seed is a real feature — it hands the kernel
    # entropy before userspace exists — and it needs a writable ESP to refresh
    # the seed on each boot. JinX mounts the ESP read-only, because the
    # bootloader and the kernel are part of the signed image and an update is
    # the only thing that should be rewriting them. Revisit when Phase 7's
    # updater is writing to the ESP anyway and there is somewhere safe to put
    # a seed.
    ln -sfn /dev/null "$DESTDIR/etc/systemd/system/systemd-boot-random-seed.service"

    # Masked, not merely disabled. systemd-update-done answers the question
    # "has /usr changed since /etc was last reconciled with it", and reconciles
    # them by writing to /etc — which cannot happen here. On an image-based
    # system the question has no meaning either: /usr and /etc are replaced
    # together, as one image, or not at all.
    ln -sfn /dev/null "$DESTDIR/etc/systemd/system/systemd-update-done.service"

    # journald keeps its journal on /data once that is mounted; until then it
    # buffers in /run, which is why the flush is a separate unit upstream.
    install -d "$DESTDIR/etc/systemd"
    cat > "$DESTDIR/etc/systemd/journald.conf" <<'EOF'
[Journal]
Storage=persistent
# Off, after trying it on. Forwarding the journal to the console duplicates
# every message systemd already prints as a status line, and on an emulated
# serial port that traffic is slow enough to measurably delay the boot it is
# supposed to be reporting on. What made it unnecessary is that the units
# whose output actually has to be visible ask for
# the console themselves with StandardOutput=journal+console, which is both
# more precise and free for everything else. MaxLevelConsole stays at its
# default, info: any lower drops what those units say as well.
ForwardToConsole=no
SystemMaxUse=256M
EOF

    # Upstream's waits for what /var/log/journal is on, but not through the link
    # that /var is: it came before /data was there, and the journal stayed in /run,
    # gone with the next start.
    install -d "$DESTDIR/usr/lib/systemd/system/systemd-journal-flush.service.d"
    cat > "$DESTDIR/usr/lib/systemd/system/systemd-journal-flush.service.d/jinx.conf" <<'EOF'
[Unit]
RequiresMountsFor=/data/var/log/journal
EOF

    # /data is empty on a fresh image. tmpfiles creates the rest of /var from
    # systemd's own var.conf; these are the directories that are JinX's, not
    # systemd's, and the ones the symlinks above point at.
    install -d "$DESTDIR/usr/lib/tmpfiles.d"
    cat > "$DESTDIR/usr/lib/tmpfiles.d/jinx.conf" <<EOF
# The writable half of the system, created on first boot under /data.
d /data              0755 root root -
d /data/var          0755 root root -
d /data/home         0755 root root -
d /data/root         0700 root root -
d /data/srv          0755 root root -
d /data/opt          0755 root root -
d /data/Applications 0755 root root -
# What an administrator set for everyone (src/SettingsStore). It is there from the
# start, since the settings are told of a change by watching it.
d /data/settings     0755 root root -

# The first user's home. It cannot be shipped in the image — /home is a symlink
# onto the partition that does not exist until first boot — so tmpfiles creates
# it, which is also what would happen for any later account.
d /data/home/$JINX_USER 0700 $JINX_USER $JINX_USER -
EOF
}

# _installed_in_sysroot <absolute path> — is this executable really there?
#
# A symlink with an absolute target is resolved by the shell against the build
# container's root, where it does not exist, so -x on the link would say
# "missing" about a file that is present. One level is followed by hand.
_installed_in_sysroot() {
    local path="$1" target

    if [ -L "$SYSROOT$path" ]; then
        target="$(readlink "$SYSROOT$path")"
        case "$target" in
            /*) path="$target" ;;
            *)  path="${path%/*}/$target" ;;
        esac
    fi

    [ -x "$SYSROOT$path" ]
}

jinx_check() {
    local missing=''
    for required in etc/passwd etc/shadow etc/group etc/fstab etc/machine-id \
                    etc/os-release usr/lib/os-release; do
        [ -e "$DESTDIR/$required" ] || missing="$missing $required"
    done
    # -L rather than -e: the enablement symlinks point at absolute paths under
    # /usr, which resolve against the *build container's* root while this runs.
    # Testing them with -e asks whether the build container has a systemd, and
    # the answer is no.
    for required in etc/systemd/system/default.target \
                    etc/systemd/system/getty.target.wants/getty@tty2.service \
                    etc/systemd/system/multi-user.target.wants/{seatd,systemd-networkd,systemd-resolved,iwd,jinx-firewall,jinx-network-prepare,jinx-nearby-prepare,avahi-daemon,jinx-disks}.service \
                    etc/systemd/system/bluetooth.target.wants/{bluetooth,jinx-bluetooth}.service \
                    etc/systemd/system/sysinit.target.wants/jinx-splash.service \
                    etc/systemd/system/graphical.target.wants/jinx-login.service \
                    etc/systemd/user/default.target.wants/jinx-{settings,beacon}.service \
                    etc/systemd/system/graphical.target.wants/jinx-open.socket \
                    etc/systemd/system/graphical.target.wants/jinx-{picker,print-panel}.socket \
                    etc/systemd/system/sockets.target.wants/cups.socket \
                    etc/systemd/system/graphical.target.wants/jinx-crash{ed.socket,-reports.service} \
                    etc/systemd/system/graphical.target.wants/jinx-power@{reboot,poweroff,suspend}.socket; do
        [ -L "$DESTDIR/$required" ] || missing="$missing $required"
    done
    [ -z "$missing" ] || { echo "jinx-system: missing$missing" >&2; return 1; }

    # The other half of image/scripts/build-image.sh's fstab guard, asserted
    # from this side too. That one refuses to assemble a disk; this one refuses
    # to finish a base, which is forty minutes earlier and names the file that
    # is wrong. Every subvolume mkfs.btrfs --subvol creates needs a line, or the
    # symlink pointing at it resolves into an empty directory in the top level
    # and the system boots with, say, an /Applications that is simply not there.
    local mount
    for mount in /data /data/home /data/Applications /data/var; do
        grep -qE "^PARTLABEL=jinx-data[[:space:]]+${mount}[[:space:]]+btrfs[[:space:]]" \
            "$DESTDIR/etc/fstab" \
            || { echo "jinx-system: /etc/fstab does not mount $mount as btrfs — see image/README.md § Mount options" >&2; return 1; }
    done
    # noatime is load-bearing rather than a preference: with relatime, reading a
    # file on a snapshotted subvolume unshares a block and grows every snapshot
    # holding it. Cheap to assert, and the failure it prevents is invisible.
    grep -qE '^PARTLABEL=jinx-data[[:space:]]+/data[[:space:]]+btrfs[[:space:]]+[^[:space:]]*noatime' \
        "$DESTDIR/etc/fstab" \
        || { echo 'jinx-system: /data is not mounted noatime — see image/README.md § Mount options' >&2; return 1; }

    # What PAM asks has to be there, or nobody gets in.
    local module
    while read -r _ _ module _; do
        [ -e "$SYSROOT/usr/lib/security/$module" ] \
            || { echo "jinx-system: a login needs $module, which is not in the sysroot" >&2; return 1; }
    done < <(grep -hv "^#" "$DESTDIR"/usr/lib/pam.d/* "$SYSROOT/usr/lib/pam.d/systemd-user" | grep .)

    # Every login shell has to exist in the image, or the prompt is reached and
    # then immediately loses to "no such file or directory". Checked for every
    # account rather than just root, because the interesting one is the
    # user whose shell is zsh.
    local account shell
    while IFS=: read -r account _ _ _ _ _ shell; do
        case "$shell" in
            /usr/bin/false|'') continue ;;
        esac
        _installed_in_sysroot "$shell" \
            || { echo "jinx-system: $account's shell $shell is not in the sysroot" >&2; return 1; }
    done < "$DESTDIR/etc/passwd"

    # A user whose shell is zsh, and a root account whose shell is not — so
    # that the rescue path does not depend on the thing being rescued.
    grep -q "^$JINX_USER:.*:/usr/bin/zsh\$" "$DESTDIR/etc/passwd" \
        || { echo "jinx-system: $JINX_USER does not land in zsh" >&2; return 1; }
    grep -q '^root:.*:/usr/bin/bash$' "$DESTDIR/etc/passwd" \
        || { echo 'jinx-system: root no longer has a POSIX rescue shell' >&2; return 1; }

    # An empty second field would let anyone in without a password; a literal
    # '!' would let nobody in at all. Both are easy to produce by accident here.
    local hash
    hash="$(awk -F: '$1 == "root" { print $2 }' "$DESTDIR/etc/shadow")"
    case "$hash" in
        '$'*) ;;
        *) echo "jinx-system: root's password field is '$hash', which is not a hash" >&2; return 1 ;;
    esac
}
