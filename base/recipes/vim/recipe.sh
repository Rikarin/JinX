# shellcheck shell=bash
# vim, which is vi here too.
#
# It keeps its state in the user's home (~/.viminfo). A user without a ~/.vimrc
# gets upstream's defaults.vim: syntax colors, the mouse, and the place where a
# file was left.

RECIPE_SOURCE="vim"
RECIPE_DEPENDS="glibc-runtime ncurses"

jinx_build() {
    # It is built where the source is, and that is shared.
    cp -a "$SRCDIR/." "$BUILDDIR/"

    # `:version` says when it was compiled, and two builds are to be the same.
    SOURCE_DATE_EPOCH="$(stat -c %Y "$SRCDIR/src/version.c")"
    export SOURCE_DATE_EPOCH

    # From src: the configure above it goes to $SRCDIR, which is the driver's.
    # The last ones are what configure would run a program for.
    cd src
    CFLAGS=-O2 LDFLAGS=-s ./configure \
        --host="$TARGET_TRIPLE" \
        --prefix=/usr \
        --with-features=normal \
        --with-tlib=ncursesw \
        --with-compiledby=JinX \
        --without-local-dir \
        --disable-nls \
        --disable-gui \
        --without-x \
        --with-wayland=no \
        --disable-gpm \
        --disable-sysmouse \
        --disable-acl \
        --disable-selinux \
        --disable-smack \
        --disable-canberra \
        --disable-libsodium \
        --disable-netbeans \
        --disable-icon-cache-update \
        --disable-desktop-database-update \
        vim_cv_uname_output=Linux \
        vim_cv_toupper_broken=no \
        vim_cv_terminfo=yes \
        vim_cv_tgetent=zero \
        vim_cv_getcwd_broken=no \
        vim_cv_timer_create_works=yes \
        vim_cv_stat_ignores_slash=no \
        vim_cv_memmove_handles_overlap=yes

    make -j"$JOBS"
    make DESTDIR="$DESTDIR" STRIP=true CROSS_COMPILING=1 \
        installvimbin installrtbase installpack installtools installlinks

    ln -s vim "$DESTDIR/usr/bin/vi"

    local runtime
    runtime="$(echo "$DESTDIR"/usr/share/vim/vim[0-9]*)"
    install -m644 -t "$runtime/spell" ../runtime/spell/en.utf-8.spl

    # For other systems, printers, and languages the image has no programs for.
    rm -rf "${runtime:?}"/{macros,print,tools,tutor,lang,keymap}

    # What `:help` opens stays, without the history of versions, which is half
    # of it, and without what the index has for that.
    rm -f "$runtime"/doc/{version[4-9],todo}.txt "$runtime"/doc/*.pl
    sed -i -E '/\t(version[4-9]|todo)\.txt\t/d' "$runtime/doc/tags"

    # Upstream installs its pages in several languages, and some of programs
    # that are not here.
    find "$DESTDIR/usr/share/man" -mindepth 1 -maxdepth 1 ! -name man1 -exec rm -r {} +
    rm "$DESTDIR"/usr/share/man/man1/{evim,vimtutor}.1
}

jinx_check() {
    jinx_check_program "$DESTDIR/usr/bin/vim" "$DESTDIR/usr/bin/xxd" || return 1

    # An edit, with the runtime that was installed.
    printf 'one\n' > edited
    VIMRUNTIME="$(echo "$DESTDIR"/usr/share/vim/vim[0-9]*)" TERM=dumb \
        "$QEMU" -L "$SYSROOT" "$DESTDIR/usr/bin/vim" -Nes -u DEFAULTS -i NONE \
        -c '%s/one/two/' -c wq edited < /dev/null
    [ "$(cat edited)" = 'two' ] || { echo 'vim: did not edit a file' >&2; return 1; }
}
