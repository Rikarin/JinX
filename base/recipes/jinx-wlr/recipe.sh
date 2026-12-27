# shellcheck shell=bash
# jinx-wlr — the C half of JinX's compositor.
#
# Source lives in this recipe's src/ rather than under src/ with the rest of
# JinX's own code, and that is a deliberate trade rather than an oversight.
# The library is cross-compiled with clang against a sysroot that has wlroots
# in it, which is exactly what a recipe does. Keeping the source here also keeps it
# in the rebuild stamp, which hashes the whole recipe directory, so editing a
# .c file rebuilds the library. Source in a directory the driver cannot see
# would need a second staleness mechanism to get that right.
#
# What it is for, and where the line between C and the compositor falls, is documented at
# the top of src/jinx-wlr.h. The two JinX protocol extensions it implements
# are in base/recipes/jinx-protocols, and the contract they express is in
# trinix2 docs/vixen-platform-contract.md.

RECIPE_SOURCE=""
RECIPE_DEPENDS="wlroots wayland wayland-protocols wayland-scanner jinx-protocols \
                libxkbcommon pixman"

jinx_build() {
    local wayland_protocols jinx_protocols
    wayland_protocols="$(pkg-config --variable=pkgdatadir wayland-protocols)"
    jinx_protocols="$(pkg-config --variable=pkgdatadir jinx-protocols)"

    # wlroots' installed <wlr/types/wlr_xdg_shell.h> includes
    # "xdg-shell-protocol.h", which wlroots generates during its own build and
    # does not install. Every wlroots consumer therefore regenerates it — from
    # the same XML, with the same scanner, so it is the same file.
    local generated=()
    wayland-scanner server-header \
        "$wayland_protocols/stable/xdg-shell/xdg-shell.xml" \
        "$BUILDDIR/xdg-shell-protocol.h"

    # And the xdg-shell *code*, not just its header, because JinX's own
    # protocols take an xdg_toplevel as an argument. wayland-scanner emits a
    # reference to xdg_toplevel_interface for that and defines it nowhere;
    # wlroots has a definition but `private-code` gave it hidden visibility, on
    # purpose, so that two libraries embedding the same protocol cannot collide.
    # The reference therefore resolves to nothing, the library loads no further,
    # and it is reported as a missing shared library — which is a long way from
    # what actually happened.
    wayland-scanner private-code \
        "$wayland_protocols/stable/xdg-shell/xdg-shell.xml" \
        "$BUILDDIR/xdg-shell-protocol.c"
    generated+=("$BUILDDIR/xdg-shell-protocol.c")

    # JinX's own protocols. The generated glue is compiled in rather than
    # linked from somewhere: it is a few hundred bytes of dispatch tables, and
    # a shared library for it would be a versioning problem in exchange for
    # nothing.
    local protocol name
    for protocol in "$jinx_protocols"/*.xml; do
        name="$(basename "$protocol" .xml)"
        wayland-scanner server-header "$protocol" "$BUILDDIR/$name-protocol.h"
        wayland-scanner private-code  "$protocol" "$BUILDDIR/$name-protocol.c"
        generated+=("$BUILDDIR/$name-protocol.c")
    done
    [ "${#generated[@]}" -gt 0 ] \
        || { echo 'jinx-wlr: no JinX protocol XML found' >&2; return 1; }

    local cflags=() ldflags=()
    # One pkg-config call, so a missing dependency fails here rather than as an
    # undefined symbol at the end of the link.
    mapfile -t cflags < <(pkg-config --cflags wlroots-0.19 wayland-server xkbcommon pixman-1 | tr ' ' '\n' | grep -v '^$')
    mapfile -t ldflags < <(pkg-config --libs wlroots-0.19 wayland-server xkbcommon pixman-1 | tr ' ' '\n' | grep -v '^$')

    "$CC" -shared -fPIC -O2 -std=c11 \
        `# wlroots' headers refuse to compile without an acknowledgement that` \
        `# its API is not stable. JinX pins the version for that reason.` \
        -DWLR_USE_UNSTABLE \
        -Wall -Wextra -Werror \
        -I"$BUILDDIR" \
        "${cflags[@]}" \
        -o "$BUILDDIR/libjinx-wlr.so" \
        "$RECIPE_DIR/src/jinx-wlr.c" \
        "$RECIPE_DIR/src/jinx-shell.c" \
        "${generated[@]}" \
        "${ldflags[@]}" \
        -Wl,-soname,libjinx-wlr.so.1

    install -d "$DESTDIR/usr/lib" "$DESTDIR/usr/include"
    install -m 755 "$BUILDDIR/libjinx-wlr.so" "$DESTDIR/usr/lib/libjinx-wlr.so.1"
    ln -sfn libjinx-wlr.so.1 "$DESTDIR/usr/lib/libjinx-wlr.so"
    install -m 644 "$RECIPE_DIR/src/jinx-wlr.h" "$DESTDIR/usr/include/jinx-wlr.h"
}

jinx_check() {
    local lib="$DESTDIR/usr/lib/libjinx-wlr.so.1"

    # Everything the managed side calls by name. A typo in a DllImport is a
    # runtime EntryPointNotFoundException inside a compositor with no console,
    # so the names are checked while there is still somewhere to print.
    local symbols missing=''
    symbols="$(llvm-nm --defined-only --dynamic "$lib" | awk '{ print $NF }')"
    for symbol in jinx_wlr_create jinx_wlr_start jinx_wlr_socket \
                  jinx_wlr_run jinx_wlr_terminate jinx_wlr_destroy \
                  jinx_wlr_output_size \
                  jinx_wlr_toplevel_title jinx_wlr_toplevel_app_id \
                  jinx_wlr_toplevel_set_position jinx_wlr_toplevel_set_size \
                  jinx_wlr_toplevel_get_box jinx_wlr_toplevel_focus \
                  jinx_wlr_toplevel_close jinx_wlr_toplevel_at \
                  jinx_wlr_cursor_position jinx_wlr_pointer_passthrough \
                  jinx_wlr_toplevel_control_at jinx_wlr_toplevel_in_drag_region \
                  jinx_wlr_toplevel_send_control_hover \
                  jinx_wlr_toplevel_send_control_activated \
                  jinx_wlr_toplevel_menu \
                  jinx_wlr_menu_send_activated jinx_wlr_menu_send_about_to_show \
                  jinx_wlr_menu_send_closed; do
        grep -qx "$symbol" <<<"$symbols" || missing="$missing $symbol"
    done
    [ -z "$missing" ] || { echo "jinx-wlr: not exported:$missing" >&2; return 1; }

    # The protocol glue is linked in, not left out: these are the interface
    # descriptions the globals are advertised from, and without them the
    # compositor starts and simply offers nothing.
    #
    # Looked for in the full symbol table rather than the dynamic one, because
    # `wayland-scanner private-code` gives them hidden visibility on purpose —
    # two libraries in one process embedding the same protocol must not export
    # colliding definitions of it. Hidden is the correct outcome here; absent
    # would not be.
    local internal
    internal="$(llvm-nm --defined-only "$lib" | awk '{ print $NF }')"
    for symbol in jinx_shell_v1_interface jinx_shell_surface_v1_interface \
                  jinx_menu_manager_v1_interface jinx_menu_v1_interface; do
        grep -qx "$symbol" <<<"$internal" \
            || { echo "jinx-wlr: $symbol is missing — protocol glue not linked" >&2; return 1; }
    done

    llvm-readelf --dynamic "$lib" | grep -q 'libwlroots-0.19' \
        || { echo 'jinx-wlr: not linked against wlroots' >&2; return 1; }

    # No dangling protocol references.
    #
    # A wl_interface this library names but does not define resolves to nothing
    # at load time, and the whole library then fails to load — which a caller
    # reports as "unable to load shared library 'jinx-wlr' or one of its
    # dependencies", pointing at everything except the cause. Interfaces are
    # always defined by the generated code, never imported, so an undefined one
    # means a protocol whose glue was not compiled in.
    # Resolved against the sysroot rather than guessed at by name: the core
    # wl_* interfaces really are imported, from libwayland-server, while every
    # extension's interface has to be compiled in. Only the sysroot knows which
    # is which, and asking it is both exact and cheap.
    #
    # Every pipeline here is allowed to come back empty: grep exits non-zero
    # when it matches nothing, and llvm-nm exits non-zero on the ASCII linker
    # scripts that sit among the sysroot's .so files. Neither is a failure, and
    # under errexit both would abort the check without printing anything —
    # which is a worse outcome than the bug being looked for.
    local wanted provided dangling
    wanted="$(llvm-nm --undefined-only --dynamic "$lib" | awk '{ print $NF }' \
              | sed 's/@.*//' | grep '_interface$' | sort -u || true)"
    if [ -z "$wanted" ]; then
        return 0
    fi

    provided="$(find "$SYSROOT/usr/lib" -name '*.so*' -type f -print0 2>/dev/null \
                | xargs -0 -n1 llvm-nm --defined-only --dynamic 2>/dev/null \
                | awk '{ print $NF }' | sed 's/@.*//' | sort -u || true)"
    dangling="$(comm -23 <(printf '%s\n' "$wanted") <(printf '%s\n' "$provided") || true)"

    [ -z "$dangling" ] || {
        echo "jinx-wlr: undefined protocol interfaces:" $dangling >&2
        echo "jinx-wlr: generate that protocol's private-code into this library" >&2
        return 1
    }
}
