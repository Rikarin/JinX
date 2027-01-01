#!/usr/bin/env bash
# no-preset.sh <root filesystem> — takes out the account whose password everyone
# knows, and lets nobody log in as root.
#
# For an image that is for people: the login window asks for the first account. The
# base has the account for developing and for the tests, which log in as it.
set -euo pipefail

rootfs="${1:?usage: no-preset.sh <root filesystem>}"
die() { printf 'no-preset.sh: %s\n' "$*" >&2; exit 1; }

preset="$(awk -F: '$3 == 1000 { print $1 }' "$rootfs/etc/passwd")"
[ -n "$preset" ] || die 'there is no account to take out'

for file in passwd group shadow gshadow; do
    # Its own line, and it as a member of a group.
    awk -F: -v OFS=: -v preset="$preset" -v file="$file" '
        $1 == preset { next }
        file ~ /group$|^gshadow$/ {
            count = split($4, members, ","); $4 = ""
            for (at = 1; at <= count; at++)
                if (members[at] != preset) $4 = $4 ($4 == "" ? "" : ",") members[at]
        }
        file == "shadow" && $1 == "root" { $2 = "!*" }
        { print }' "$rootfs/etc/$file" > "$rootfs/etc/$file.new"
    # Into the file there is, which keeps its owner and mode.
    cat "$rootfs/etc/$file.new" > "$rootfs/etc/$file"
    rm "$rootfs/etc/$file.new"
done

sed -i "\\|^d /data/home/$preset |d" "$rootfs/usr/lib/tmpfiles.d/jinx.conf"
rm -rf "$rootfs/usr/share/factory/data/home/${preset:?}"

# Nobody is left who can log in, by any way there is.
left="$(awk -F: '$3 >= 1000 && $3 < 60000 { print $1 }' "$rootfs/etc/passwd")"
[ -z "$left" ] || die "$left can still log in"
left="$(awk -F: '$2 !~ /^[!*]/ { print $1 }' "$rootfs/etc/shadow")"
[ -z "$left" ] || die "$left still has a password"
! grep -Eqr "(^|[:,/])$preset([:,/ ]|\$)" "$rootfs/etc/passwd" "$rootfs/etc/group" "$rootfs/etc/shadow" \
    "$rootfs/etc/gshadow" "$rootfs/usr/lib/tmpfiles.d/jinx.conf" || die "$preset is still named"
