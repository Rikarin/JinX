#!/bin/bash
# The service with the kernel's own file systems and another computer's Samba. Disks are
# files behind loop devices, which the service takes for a stick by what /sys and udev say
# here: both are this script's. That takes CAP_SYS_ADMIN, CAP_MKNOD and the loop devices: it
# is run in a container of its own (scripts/test-compositor.sh).
#
# What the kernel here does not know is left out, and said.
#
#   disks.sh <jinx-disks> <jinx-installer> <jinx-bundle> <base/recipes>
set -euo pipefail
program="$(realpath "$1")" installer="$(realpath "$2")" bundle="$(realpath "$3")" recipes="$(realpath "$4")"
work="$(mktemp -d)"
log="$work/log"

finish() {
    local status=$?
    trap - EXIT
    [ "$status" = 0 ] || { echo "-- what is there"; "$program" list || true; echo "-- the log"; tail -n 30 "$log" || true; }
    # shellcheck disable=SC2046
    kill $(jobs -p) 2> /dev/null || true
    wait 2> /dev/null || true
    for place in /Volumes/*; do umount -l "$place" 2> /dev/null || true; done
    for loop in "$work"/*.loop; do [ ! -s "$loop" ] || losetup -d "$(cat "$loop")" 2> /dev/null || true; done
    for place in /sys/class/block /Volumes /run/dbus /run/udev /usr/share/jinx/pki /data/Applications /var/lib/jinx-disks; do umount -l "$place" 2> /dev/null || true; done
    exit "$status"
}
trap finish EXIT
export LC_ALL=C.UTF-8

fail() { echo "disks: $*" >&2; exit 1; }
until_() {
    local what="$1" deadline=$((SECONDS + 20))
    shift
    until "$@" > /dev/null 2>&1; do
        [ "$SECONDS" -lt "$deadline" ] || fail "waited in vain: $what"
        sleep 0.1
    done
}
# <text> <command>…: it does not work, and says that.
refused() {
    local text="$1" said
    shift
    if said="$("$@" 2>&1)"; then fail "worked: $*"; fi
    [[ "$said" == *"$text"* ]] || fail "$* says: $said"
}
# As somebody who is no administrator and not at the screen.
nobody() { setpriv --reuid=65534 --regid=65534 --clear-groups --bounding-set=-all "$@"; }
field() { "$program" list | awk -F '\t' -v id="$1" -v n="$2" '$1 == id { print $n }'; }
is() { [ "$(field "$1" "$2")" = "$3" ]; }
is_there() { [ -n "$(field "$1" 1)" ]; }
is_empty() { [ -z "$(ls -A "$1")" ]; }

# <file system>: whether the kernel has it. One that it does not know is another error than
# a disk that is not there.
knows() { [[ "$(mount -t "$1" /dev/null /mnt 2>&1)" != *"unknown filesystem"* ]]; }

[ -e /dev/loop-control ] || mknod /dev/loop-control c 10 237
for number in {0..31}; do [ -e "/dev/loop$number" ] || mknod "/dev/loop$number" b 7 "$number"; done

# Empty ones of its own.
for place in /Volumes /sys/class/block /run/dbus /run/udev /usr/share/jinx/pki /data/Applications; do
    [ -d "$place" ] || mkdir -p "$place"
    mount -t tmpfs tmpfs "$place"
done
# The kernel mounts no image that is kept in memory or in a container's own files.
truncate -s 300M "$work/kept.img"
mkfs.btrfs -q "$work/kept.img"
mkdir -p /var/lib/jinx-disks
mount -o loop "$work/kept.img" /var/lib/jinx-disks
mkdir -p /run/udev/data
install -D -m 644 -t /usr/share/dbus-1/system.d "$recipes/jinx-disks/io.jinx.Disks.conf" "$recipes/jinx-installer/io.jinx.Installer.conf"
install -D -m 644 -t /usr/share/polkit-1/actions "$recipes/jinx-disks/io.jinx.Disks.policy" "$recipes/jinx-installer/io.jinx.Installer.policy"
dbus-daemon --system --nofork --nopidfile > "$work/bus" 2>&1 &
until_ "the bus" test -S /run/dbus/system_bus_socket
/usr/lib/polkit-1/polkitd --no-debug > "$work/polkit" 2>&1 &
until_ "who says yes" dbus-send --system --print-reply --dest=org.freedesktop.PolicyKit1 / org.freedesktop.DBus.Peer.Ping
"$program" > "$log" 2>&1 &
until_ "the service" "$program" list
# It ends by itself when nobody calls, and the bus would start it anew.
up() {
    "$installer" > "$work/installer" 2>&1 &
    until_ "what installs" dbus-send --system --print-reply --dest=io.jinx.Installer / org.freedesktop.DBus.Peer.Ping
}

# <name> <format> <label> <sequence>: a disk of its own with one part, as the kernel and udev
# tell of a stick.
plug() {
    local number base="/sys/class/block" loop its="$work/sys/$1"
    [ -s "$work/$1.loop" ] || losetup --find --show "$work/$1.img" > "$work/$1.loop"
    loop="$(cat "$work/$1.loop")"
    number="$(stat -c '%Hr:%Lr' "$loop")"
    ln -sfn "$loop" "/dev/$1"
    ln -sfn "$loop" "/dev/${1}1"
    mkdir -p "$its/${1}1"
    echo "$number" > "$its/${1}1/dev"
    echo 1 > "$its/${1}1/partition"
    echo $(($(stat -c %s "$work/$1.img") / 512)) > "$its/${1}1/size"
    echo 1 > "$its/removable"
    echo "$4" > "$its/diskseq"
    echo 0 > "$its/ro"
    ln -sfn "$its" "$base/$1"
    ln -sfn "$its/${1}1" "$base/${1}1"
    printf 'E:ID_BUS=usb\nE:ID_FS_TYPE=%s\nE:ID_FS_LABEL_ENC=%s\n' "$2" "$3" > /run/udev/data/new
    mv /run/udev/data/new "/run/udev/data/b$number"
}
pull() {
    unlink "/sys/class/block/${1:?}1"
    unlink "/sys/class/block/${1:?}"
    unlink "/run/udev/data/b$(stat -c '%Hr:%Lr' "$(cat "$work/$1.loop")")"
}

echo "== each file system"
at=0
for format in vfat exfat ext4 btrfs ntfs; do
    at=$((at + 1)) name="sdq$format"
    kernel="$format"
    [ "$format" != ntfs ] || kernel=ntfs3
    knows "$kernel" || { echo "$format is left out: this kernel does not know it"; continue; }
    truncate -s 200M "$work/$name.img"
    case "$format" in
        vfat) mkfs.vfat -F 32 -n STICK "$work/$name.img" ;;
        exfat) mkfs.exfat -L 'My Stick' "$work/$name.img" ;;
        ext4) mkfs.ext4 -q -L ext "$work/$name.img" ;;
        btrfs) mkfs.btrfs -q -L better "$work/$name.img" ;;
        ntfs) mkfs.ntfs -q -F -f -L other "$work/$name.img" ;;
    esac > /dev/null 2>&1 || fail "no $format was made"
    plug "$name" "$format" "$format\\x20stick" "$at"
    until_ "$format is there" is_there "${name}1"
    place="$("$program" mount "${name}1")"
    [ "$place" = "/Volumes/$format stick" ] || fail "$format is at $place"
    [[ "$(findmnt -n -o OPTIONS --target "$place")" == *nosuid*nodev* ]] || fail "$format lets programs be another's"
    if [ "$format" = ntfs ]; then
        is "${name}1" 6 read-only || fail "NTFS is written"
        refused "ead-only" touch "$place/a"
    else
        echo "kept, äöü" > "$place/für dich.txt"
        # As on every other system, where these are one.
        case "$format" in vfat | exfat) [ -e "$place/für DICH.TXT" ] || fail "$format tells capitals apart" ;; esac
    fi
    # One that is open is not let go of, and is said whose it is.
    (cd "$place" && exec sleep 30) &
    holder=$!
    until_ "sleep holds it" test "/proc/$holder/cwd" -ef "$place"
    until_ "that is sleep" grep -qx sleep "/proc/$holder/comm"
    refused "in use by sleep" "$program" eject "${name}1"
    kill "$holder"
    wait "$holder" 2> /dev/null || true
    "$program" eject "${name}1"
    ! is_there "${name}1" || fail "$format is still shown"
    [ ! -e "$place" ] || fail "the folder of $format is still there"
    # It is in still, and is another when it was put in anew.
    pull "$name"
    plug "$name" "$format" "$format\\x20stick" $((at + 10))
    until_ "$format is there again" "$program" mount "${name}1"
    [ "$format" = ntfs ] || [ "$(cat "$place/für dich.txt")" = "kept, äöü" ] || fail "$format did not keep the file"
    if [ "$format" = ntfs ]; then
        refused "cannot be done" "$program" check "${name}1"
    else
        "$program" check "${name}1" > "$work/check" || fail "$format is not sound: $(cat "$work/check")"
        "$program" erase "${name}1" "$format" EMPTY
        [ -d /Volumes/EMPTY ] || fail "$format has no new name"
        [ -z "$(find /Volumes/EMPTY -name 'für*')" ] || fail "$format was not erased"
        refused "cannot be called" "$program" erase "${name}1" "$format" "-x"
    fi
    # Pulled out while it is in use.
    pull "$name"
    until_ "$format is gone" is_empty /Volumes
    losetup -d "$(cat "$work/$name.loop")"
    : > "$work/$name.loop"
    echo "$format"
done

echo "== names that are somebody else's"
truncate -s 64M "$work/sdz.img"
mkfs.vfat "$work/sdz.img" > /dev/null
plug sdz vfat '..\x2f..\x2fetc\x0a' 30
until_ "the stick" is_there sdz1
place="$("$program" mount sdz1)"
[ "$place" = '/Volumes/:..:etc' ] || fail "it is at $place"
refused "not allowed" nobody "$program" eject sdz1
refused "not allowed" nobody "$program" erase sdz1 vfat X
"$program" eject sdz1

echo "== images"
export HOME="$work/home"
mkdir -p "$HOME" "$work/Trial.app/Contents/Bin"
cp /bin/true "$work/Trial.app/Contents/Bin/trial"
cat > "$work/Trial.app/Contents/Info.json" <<'J'
{"schema": "jinx.bundle/1", "identifier": "org.example.Trial", "name": "Trial", "version": "1.0.0", "entryPoint": "Contents/Bin/trial"}
J
"$bundle" sign "$work/Trial.app" > "$work/signed" 2>&1 || fail "$(cat "$work/signed")"
"$bundle" image "$work/Trial.app" > "$work/signed" 2>&1 || fail "$(cat "$work/signed")"
image="$(ls "$work"/*.jdi)"
# The system trusts somebody, and not this one.
cp -R "$work/Trial.app" "$work/Other.app"
HOME="$work/other" "$bundle" sign "$work/Other.app" > "$work/signed" 2>&1 || fail "$(cat "$work/signed")"
install -D -m 644 "$work/other/.local/share/jinx/signing/root.pem" /usr/share/jinx/pki/roots/other.pem
refused "does not trust" "$program" open "$image"
install -D -m 644 "$HOME/.local/share/jinx/signing/root.pem" /usr/share/jinx/pki/roots/own.pem
if [ "$(printf '6.12\n%s\n' "$(uname -r)" | sort -V | head -n 1)" = 6.12 ]; then
place="$("$program" open "$image")"
[ -x "$place/Trial.app/Contents/Bin/trial" ] || fail "the application is not in $place"
[ "$("$program" open "$image")" = "$place" ] || fail "it is there twice"
refused "ead-only" touch "$place/a"
"$program" eject "$("$program" list | awk -F '\t' '$3 == "image" { print $1 }')"
is_empty /var/lib/jinx-disks/images || fail "its copy is still there"
else
    echo "showing one is left out: this kernel is older than 6.12"
fi
# Another file by then, which is not what is shown.
cp "$image" "$work/changed.jdi"
printf 'x' | dd of="$work/changed.jdi" bs=1 seek=5000 conv=notrunc 2> /dev/null
refused "changed after" "$program" open "$work/changed.jdi"
refused "no image" "$program" open /bin/true
refused "no image" "$program" open /dev/zero
is_empty /var/lib/jinx-disks/images || fail "a copy is still there"

echo "== installing"
up
there=/data/Applications
# Who cannot open it themselves cannot hand it over.
chmod 700 "$work"
refused "PermissionDenied" nobody "$installer" "$work/Trial.app"
chmod 755 "$work"
refused "not allowed" nobody "$installer" "$work/Trial.app"
is_empty "$there" || fail "something is left of what was not allowed"
[ "$("$installer" "$work/Trial.app")" = /Applications/Trial.app ] || fail "it is somewhere else"
cmp "$work/Trial.app/Contents/Bin/trial" "$there/Trial.app/Contents/Bin/trial"
[ "$(stat -c '%U %a' "$there/Trial.app/Contents/Bin/trial")" = "root 755" ] || fail "others can change it"
# In place of itself, and of no other.
"$installer" "$work/Trial.app" > /dev/null
cp -R "$work/Trial.app" "$work/Else.app"
sed -i 's/org.example.Trial/org.example.Else/' "$work/Else.app/Contents/Info.json"
"$bundle" sign "$work/Else.app" > "$work/signed" 2>&1 || fail "$(cat "$work/signed")"
refused "another application is called" "$installer" "$work/Else.app"
# One that was changed, one that nobody trusted signed, one that leads elsewhere, and none.
cp -R "$work/Trial.app" "$work/Bad.app"
echo more >> "$work/Bad.app/Contents/Bin/trial"
refused "were signed" "$installer" "$work/Bad.app"
sed -i 's/^.*$//' "$work/Bad.app/Contents/_Signature/certificates.pem"
refused "" "$installer" "$work/Bad.app"
ln -s /etc/shadow "$work/Else.app/Contents/shadow"
refused "is no file" "$installer" "$work/Else.app"
refused "NotADirectory" "$installer" /etc/passwd
[ "$(ls -A "$there")" = Trial.app ] || fail "something is left: $(ls -A "$there")"

knows cifs || { echo "shared folders are left out: this kernel does not know them"; exit 0; }
echo "== shared folders"
mkdir -p "$work/shared" /run/samba
echo "over there" > "$work/shared/file"
id ada > /dev/null 2>&1 || useradd -M ada
chown -R ada "$work/shared"
chmod 755 "$work"
cat > "$work/smb.conf" <<C
[global]
    server role = standalone server
    map to guest = never
    log file = $work/smb.log
    bind interfaces only = yes
    interfaces = lo
[Photos]
    path = $work/shared
    read only = no
C
printf 'pass,uid=0\npass,uid=0\n' | smbpasswd -c "$work/smb.conf" -a -s ada > /dev/null
smbd --foreground --no-process-group -s "$work/smb.conf" > "$work/smbd" 2>&1 &
until_ "Samba" bash -c ': < /dev/tcp/127.0.0.1/445'
refused "password is wrong" "$program" connect localhost Photos ada <<< "wrong"
refused "shares no folder" "$program" connect localhost Nothing ada <<< "pass,uid=0"
refused "no such address" "$program" connect localhost "../Photos" ada <<< "x"
refused "no such address" "$program" connect "localhost,uid=5" Photos ada <<< "x"
# A comma in a password is a letter of it.
place="$("$program" connect localhost Photos ada <<< "pass,uid=0")"
[ "$(cat "$place/file")" = "over there" ] || fail "the file is not in $place"
echo back > "$place/new"
[ "$(cat "$work/shared/new")" = back ] || fail "nothing was written there"
if grep -q 'pass,uid' /proc/mounts; then fail "everybody can read the password"; fi
"$program" eject //localhost/Photos
is_empty /Volumes || fail "something is left"
echo "all is well"
