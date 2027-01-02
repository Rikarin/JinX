# shellcheck shell=bash
# Lua, within WirePlumber alone.
#
# What PipeWire's session manager does with a device or a stream is written in Lua, and
# this is its interpreter. It is a static library and no program: nothing else on JinX
# is to grow a need for it.

RECIPE_SOURCE="lua"
RECIPE_DEPENDS="glibc-runtime"

jinx_build() {
    # Its makefile knows no build directory, and the source is both architectures'.
    cp -R "$SRCDIR/src" "$BUILDDIR/src"
    make -C "$BUILDDIR/src" -j"$JOBS" liblua.a \
        CC="$CC" AR="$AR rcu" RANLIB="$RANLIB" \
        MYCFLAGS='-fPIC -DLUA_USE_POSIX -DLUA_USE_DLOPEN'

    install -D -m 644 "$BUILDDIR/src/liblua.a" "$DESTDIR/usr/lib/liblua.a"
    install -d "$DESTDIR/usr/include" "$DESTDIR/usr/lib/pkgconfig"
    install -m 644 "$BUILDDIR"/src/{lua.h,luaconf.h,lualib.h,lauxlib.h,lua.hpp} "$DESTDIR/usr/include/"

    # And it has no file for pkg-config, by which alone WirePlumber finds it.
    local version
    version="$(sed -n 's/^#define LUA_VERSION_RELEASE.*//;s/^#define LUA_VERSION_M[AI][JN]OR[_N]*[[:space:]]*"*\([0-9]*\)"*.*/\1/p' "$SRCDIR/src/lua.h" | paste -sd. -)"
    cat > "$DESTDIR/usr/lib/pkgconfig/lua.pc" <<EOF
prefix=/usr
libdir=\${prefix}/lib
includedir=\${prefix}/include

Name: Lua
Description: An embeddable scripting language
Version: $version
Libs: -L\${libdir} -llua -lm -ldl
Cflags: -I\${includedir}
EOF
}

jinx_check() {
    grep -qx 'Version: 5\.4' "$DESTDIR/usr/lib/pkgconfig/lua.pc" \
        || { echo 'lua: no version in lua.pc' >&2; return 1; }
}
