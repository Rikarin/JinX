#!/usr/bin/env bash
# Writes Wlroots.sb beside this, the binding of wlroots 0.19 and of what its
# headers need of libwayland-server, xkbcommon, pixman, EGL and GLES, with `sable bindgen`.
# headers.txt names the headers. Not committed: tests/run.sh writes it.
# usage: generate.sh <JinX's protocol directory> [clang arguments for the target...]
set -euo pipefail
protocols=$(cd "$1" && pwd)
shift
cd "$(dirname "$0")"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# Says what is missing; --variable says nothing.
pkg-config --print-errors --exists wlroots-0.19 wayland-server wayland-protocols pixman-1 xkbcommon libinput egl glesv2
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
input=$(directory libinput includedir)
gles=$(directory glesv2 includedir)
egl=$(directory egl includedir)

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

sed 's/.*/#include <&>/' headers.txt > "$work/jinx_wlroots.h"
read -ra flags <<< "$(pkg-config --cflags wlroots-0.19 wayland-server xkbcommon libinput)"
sable bindgen "$work/jinx_wlroots.h" -o Wlroots.sb --module Wlroots \
    --bind-from "$wlroots" --bind-from "$work/shared" --bind-from "$xkb" \
    --bind-from "$wayland/wayland-server-core.h" --bind-from "$wayland/wayland-server-protocol.h" \
    --bind-from "$input/libinput.h" --bind-from "$wayland/wayland-util.h" --bind-from "$pixman/pixman.h" \
    --bind-from "$gles/GLES2/gl2.h" --bind-from "$egl/EGL/egl.h" \
    -- -DWLR_USE_UNSTABLE -I"$work/shared" "${flags[@]}" "$@"

# Rikarin/Sable#6714: a macro that is -1 cast to an enum does not compile. Nothing uses it.
perl -ni -e 'print unless /^public let XKB_KEYMAP_USE_ORIGINAL_FORMAT\b/' Wlroots.sb
