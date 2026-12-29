# shellcheck shell=bash
# grep: GNU's, as every Linux script expects it.

RECIPE_SOURCE="grep"
RECIPE_DEPENDS="glibc-runtime"

jinx_build() {
    # Without -P: it would bring PCRE2 for one option, which macOS's grep does
    # not have either.
    CFLAGS=-O2 LDFLAGS=-s "$SRCDIR/configure" \
        --host="$TARGET_TRIPLE" \
        --prefix=/usr \
        --disable-nls \
        --disable-perl-regexp \
        --without-libsigsegv

    make -j"$JOBS"
    make DESTDIR="$DESTDIR" install

    # Upstream's two print a warning at every call, and are run by the shell of
    # the build machine.
    printf '#!/bin/sh\nexec grep -E "$@"\n' > "$DESTDIR/usr/bin/egrep"
    printf '#!/bin/sh\nexec grep -F "$@"\n' > "$DESTDIR/usr/bin/fgrep"

    rm -rf "${DESTDIR:?}/usr/share/info"
}

jinx_check() {
    jinx_check_program "$DESTDIR/usr/bin/grep" || return 1

    local out
    out="$(printf 'one\ntwo\n' | "$QEMU" -L "$SYSROOT" "$DESTDIR/usr/bin/grep" -nE '^t(w|x)o$')"
    [ "$out" = '2:two' ] || { echo "grep: expected 2:two, got '$out'" >&2; return 1; }
}
