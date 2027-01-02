# shellcheck shell=bash
# GLib, for WirePlumber and BlueZ, which are written on it.
#
# The one large thing in the base that is there for others: the alternative was a
# session manager of our own for PipeWire. Nothing of ours may come to need it.
#
# Its tools for the build machine are scripts in Python, which run there as they are
# installed for the target: what builds against it is told where they are.

RECIPE_SOURCE="glib"
RECIPE_DEPENDS="glibc-runtime libffi pcre2 zlib"

jinx_build() {
    # What a cross build cannot try, and otherwise takes for missing: it would bring a
    # printf of its own.
    cat > "$BUILDDIR.ini" <<'EOF'
[properties]
have_c99_vsnprintf = true
have_c99_snprintf = true
have_unix98_printf = true
have_strlcpy = true
growing_stack = false
va_val_copy = true
EOF

    meson setup "$BUILDDIR" "$SRCDIR" \
        --cross-file "$MESON_CROSS" \
        --cross-file "$BUILDDIR.ini" \
        --prefix=/usr \
        --libdir=lib \
        --localstatedir=/var \
        --buildtype=release \
        -Dselinux=disabled \
        -Dlibmount=disabled \
        -Dlibelf=disabled \
        -Dsysprof=disabled \
        -Ddtrace=disabled \
        -Dsystemtap=disabled \
        -Dintrospection=disabled \
        -Dxattr=true \
        -Dfile_monitor_backend=inotify \
        -Dman-pages=disabled \
        -Ddocumentation=false \
        -Dnls=disabled \
        -Dtests=false \
        -Dinstalled_tests=false \
        -Dglib_debug=disabled \
        -Dglib_assert=false

    meson compile -C "$BUILDDIR" -j "$JOBS"
    DESTDIR="$DESTDIR" meson install -C "$BUILDDIR" --no-rebuild
}

jinx_check() {
    local missing=''
    for required in usr/lib/libglib-2.0.so.0 usr/lib/libgobject-2.0.so.0 usr/lib/libgio-2.0.so.0 usr/bin/glib-mkenums; do
        [ -e "$DESTDIR/$required" ] || missing="$missing $required"
    done
    [ -z "$missing" ] || { echo "glib: missing$missing" >&2; return 1; }
}
