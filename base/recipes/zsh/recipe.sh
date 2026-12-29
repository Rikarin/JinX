# shellcheck shell=bash
# zsh — the interactive shell a user logs into.
#
# Loadable modules are kept, though zsh can be built without them: completion,
# the line editor and the terminal's description are modules, and a zsh with
# them all linked in would start slower for each one a session never uses.

RECIPE_SOURCE="zsh"
RECIPE_DEPENDS="glibc-runtime ncurses libcap"

jinx_build() {
    # configure runs programs to learn how the target's dynamic linker behaves
    # and cannot when cross-compiling. Left alone it assumes the worst and
    # quietly builds a zsh without loadable modules. These are the answers on
    # any glibc system.
    "$SRCDIR/configure" \
        --host="$TARGET_TRIPLE" \
        --prefix=/usr \
        --bindir=/usr/bin \
        --sysconfdir=/etc \
        --enable-etcdir=/etc \
        --enable-fndir=/usr/share/zsh/functions \
        --enable-scriptdir=/usr/share/zsh/scripts \
        --enable-site-fndir=/usr/share/zsh/site-functions \
        --enable-multibyte \
        --enable-function-subdirs \
        --enable-cap \
        --disable-gdbm \
        --disable-pcre \
        --with-term-lib='ncursesw' \
        --with-tcsetpgrp \
        zsh_cv_shared_environ=yes \
        zsh_cv_shared_tgetent=yes \
        zsh_cv_shared_tigetstr=yes \
        zsh_cv_sys_dynamic_clash_ok=yes \
        zsh_cv_sys_dynamic_rtld_global=yes \
        zsh_cv_sys_dynamic_execsyms=yes \
        zsh_cv_sys_dynamic_strip_exe=yes \
        zsh_cv_sys_dynamic_strip_lib=yes \
        zsh_cv_func_dlsym_needs_underscore=no \
        zsh_cv_sys_elf=yes

    make -j"$JOBS"
    make DESTDIR="$DESTDIR" install.bin install.modules install.fns install.man

    # The versioned second name of the same binary.
    rm -f "$DESTDIR"/usr/bin/zsh-*

    # Without a ~/.zshrc this module greets a user's first login with a
    # questionnaire. /etc/zshrc already holds the answers.
    find "$DESTDIR/usr" -name 'newuser.so' -delete
    find "$DESTDIR/usr/share/zsh" -name 'zsh-newuser-install' -delete
}

jinx_check() {
    [ -x "$DESTDIR/usr/bin/zsh" ] || { echo 'zsh: /usr/bin/zsh missing' >&2; return 1; }

    # Run for real under qemu-user, with modules and functions taken from the
    # staging tree: that a module loads is what the answers above decide.
    local version out moddir
    version="$(jinx-fetch --version zsh)"
    moddir="$DESTDIR/usr/lib/zsh/$version"
    # shellcheck disable=SC2016  # expanded by the zsh being checked
    out="$("$QEMU" -L "$SYSROOT" "$DESTDIR/usr/bin/zsh" -fc '
        module_path=($1) fpath=($2/*(/) $2)
        for m in zsh/zle zsh/complist zsh/zutil zsh/terminfo zsh/datetime; do
            zmodload $m || exit 1
        done
        autoload -Uz compinit && whence -w compinit >/dev/null || exit 1
        autoload +X compinit || exit 1
        print $((6*7))' zsh "$moddir" "$DESTDIR/usr/share/zsh/functions" 2>&1)" || {
        echo "zsh: did not run under qemu-user: $out" >&2; return 1; }
    [ "$out" = '42' ] || { echo "zsh: expected 42, got '$out'" >&2; return 1; }
}
