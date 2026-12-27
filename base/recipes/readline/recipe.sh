# shellcheck shell=bash
# readline — line editing for bash.
#
# bash is the rescue shell, and line editing is what makes it usable at the
# moment it is needed. zsh has its own line editor and does not use this.

RECIPE_SOURCE="readline"
RECIPE_DEPENDS="glibc-runtime ncurses"

jinx_build() {
    "$SRCDIR/configure" \
        --host="$TARGET_TRIPLE" \
        --prefix=/usr \
        --disable-static \
        --with-curses

    # readline calls tgetent() and friends but does not link a termcap provider
    # into its own shared object unless told to. Left alone, the undefined
    # symbols surface only when something dlopens libreadline — so name the
    # library here and let the link fail now if ncurses is missing.
    make -j"$JOBS" SHLIB_LIBS='-lncursesw'
    make DESTDIR="$DESTDIR" SHLIB_LIBS='-lncursesw' install
}

jinx_check() {
    [ -e "$DESTDIR/usr/lib/libreadline.so.8" ] \
        || { echo 'readline: libreadline.so.8 missing' >&2; return 1; }

    "$READELF" --dynamic "$DESTDIR/usr/lib/libreadline.so.8" | grep -q 'libncursesw' \
        || { echo 'readline: not linked against ncurses — tgetent will be undefined at runtime' >&2; return 1; }
}
