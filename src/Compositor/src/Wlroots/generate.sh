#!/usr/bin/env bash
# Writes Wlroots.sb beside this, the binding of wlroots 0.19 and of what its
# headers need of libwayland-server, xkbcommon and pixman, with `sable bindgen`.
# headers.txt names the headers. Not committed: tests/run.sh writes it.
# usage: generate.sh <JinX's protocol directory> [clang arguments for the target...]
set -euo pipefail
protocols=$(cd "$1" && pwd)
shift
cd "$(dirname "$0")"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# Says what is missing; --variable says nothing.
pkg-config --print-errors --exists wlroots-0.19 wayland-server wayland-protocols pixman-1 xkbcommon
# <package> <variable>, under the sysroot where the package does not say so.
directory() {
    local found root=${PKG_CONFIG_SYSROOT_DIR:-}
    found=$(pkg-config "--variable=$2" "$1")
    case $found in "$root"/*) ;; *) found=$root$found ;; esac
    printf '%s' "$found"
}
wlroots=$(directory wlroots-0.19 includedir)/wlroots-0.19
wayland=$(directory wayland-server includedir)
pixman=$(directory pixman-1 includedir)/pixman-1
xkb=$(directory xkbcommon includedir)/xkbcommon

# wlroots includes these and leaves making them to whoever uses it.
mkdir "$work/shared"
wayland-scanner server-header \
    "$(directory wayland-protocols pkgdatadir)/stable/xdg-shell/xdg-shell.xml" \
    "$work/shared/xdg-shell-protocol.h"
wayland-scanner server-header \
    "$(directory wayland-protocols pkgdatadir)/staging/cursor-shape/cursor-shape-v1.xml" \
    "$work/shared/cursor-shape-v1-protocol.h"
wayland-scanner server-header \
    "$(directory wayland-protocols pkgdatadir)/unstable/pointer-constraints/pointer-constraints-unstable-v1.xml" \
    "$work/shared/pointer-constraints-unstable-v1-protocol.h"
wayland-scanner server-header "$protocols/wlr-layer-shell-unstable-v1.xml" "$work/shared/wlr-layer-shell-unstable-v1-protocol.h"

# Rikarin/Sable#6505: a header cannot be bound from a directory it shares with
# others, so these are bound from a copy.
cp "$wayland"/wayland-{server,server-core,server-protocol,util,version}.h \
   "$pixman"/pixman{,-version}.h "$work/shared/"

cp -R "$wlroots" "$work/wlroots"
xdg_shell="$work/wlroots/wlr/types/wlr_xdg_shell.h"
# Rikarin/Sable#3246: a struct with a nameless union is not bound. With a name
# the layout is the same.
perl -0pi -e 's/(\*popup_configure;\n\t\});/$1 role_configure;/; s/(\*popup;\n\t\});/$1 role_object;/' "$xdg_shell"
# Rikarin/Sable#2885: a function with the name of a struct makes a binding that
# does not compile.
perl -0pi -e 's/uint32_t wlr_xdg_toplevel_configure\(.*?\);//s' "$xdg_shell"
if [ "$(grep -cE 'role_configure;|role_object;' "$xdg_shell")" != 2 ] ||
   grep -q '^uint32_t wlr_xdg_toplevel_configure(' "$xdg_shell"; then
    echo 'generate.sh: wlr_xdg_shell.h is not as expected' >&2
    exit 1
fi

sed 's/.*/#include <&>/' headers.txt > "$work/jinx_wlroots.h"
read -ra flags <<< "$(pkg-config --cflags wlroots-0.19 wayland-server xkbcommon)"
sable bindgen "$work/jinx_wlroots.h" -o Wlroots.sb --module Wlroots \
    --bind-from "$work/wlroots" --bind-from "$work/shared" --bind-from "$xkb" \
    -- -DWLR_USE_UNSTABLE -I"$work/wlroots" -I"$work/shared" "${flags[@]}" "$@"

# Rikarin/Sable#6714: a macro that is -1 cast to an enum does not compile. Nothing uses it.
perl -ni -e 'print unless /^public let XKB_KEYMAP_USE_ORIGINAL_FORMAT\b/' Wlroots.sb
