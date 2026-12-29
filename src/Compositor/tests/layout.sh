#!/usr/bin/env bash
# Compares the offsets and sizes the compositor works out with those C has.
# usage: [CC=<compiler>] [PROTOCOLS=<JinX's protocol directory>] layout.sh [<what runs programs of the target>...] <program>
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

wayland-scanner server-header \
    "$(pkg-config --variable=pkgdatadir wayland-protocols)/stable/xdg-shell/xdg-shell.xml" \
    "$work/xdg-shell-protocol.h"
protocols=${PROTOCOLS:-$(pkg-config --variable=pkgdatadir jinx-protocols)}
wayland-scanner server-header \
    "$(pkg-config --variable=pkgdatadir wayland-protocols)/staging/cursor-shape/cursor-shape-v1.xml" \
    "$work/cursor-shape-v1-protocol.h"
wayland-scanner server-header \
    "$(pkg-config --variable=pkgdatadir wayland-protocols)/unstable/pointer-constraints/pointer-constraints-unstable-v1.xml" \
    "$work/pointer-constraints-unstable-v1-protocol.h"
wayland-scanner server-header "$protocols/wlr-layer-shell-unstable-v1.xml" "$work/wlr-layer-shell-unstable-v1-protocol.h"
"$@" --layout > "$work/sable.txt"
{
    printf '#include <stddef.h>\n#include <stdio.h>\n'
    sed 's/.*/#include <&>/' "$here/../src/Wlroots/headers.txt"
    echo 'int main(void) {'
    while read -r name rest; do
        if [ "$name" = sizeof ]; then
            type=${rest% *}
            echo "printf(\"sizeof $type %zu\\n\", sizeof(struct $type));"
        else
            echo "printf(\"$name %zu\\n\", offsetof(struct ${name%%.*}, ${name#*.}));"
        fi
    done < "$work/sable.txt"
    echo '}'
} > "$work/layout.c"
read -ra flags <<< "$(pkg-config --cflags wlroots-0.19 wayland-server xkbcommon)"
"${CC:-clang}" -DWLR_USE_UNSTABLE -I"$work" "${flags[@]}" "$work/layout.c" -o "$work/layout"
"${@:1:$#-1}" "$work/layout" > "$work/c.txt"
[ -s "$work/c.txt" ]
diff "$work/c.txt" "$work/sable.txt"
echo "layout: $(wc -l < "$work/c.txt") offsets and sizes are C's"
