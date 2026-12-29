# shellcheck shell=bash
# mandoc: man, apropos and whatis, as on macOS and the BSDs.
#
# One small program that formats the pages itself. man-db would bring groff and
# its C++, libpipeline and a database library.
#
# The index that man, apropos and whatis read is made when every recipe has
# installed its pages (see build-base.sh): on the running system there is
# nowhere to write it.

RECIPE_SOURCE="mandoc"
RECIPE_DEPENDS="glibc-runtime zlib less"

jinx_build() {
    # configure learns what the C library has by running programs, so it is told
    # instead: this is glibc 2.41. What it does not have mandoc brings itself.
    cp -a "$SRCDIR/." "$BUILDDIR/"
    local has=(ATTRIBUTE ENDIAN ERR FTS GETLINE GETSUBOPT ISBLANK LESS_T MKDTEMP
        MKSTEMPS NANOSLEEP O_DIRECTORY PATH_MAX REALLOCARRAY REWB_SYSV
        STRCASESTR STRLCAT STRLCPY STRNDUP STRPTIME STRSEP VASPRINTF WCHAR
        WFLAG)
    local lacks=(CMSG DIRENT_NAMLEN EFTYPE NTOHL OHASH PLEDGE PROGNAME
        RECALLOCARRAY RECVMSG REWB_BSD SANDBOX_INIT STATIC STRINGLIST
        STRTONUM SYS_ENDIAN)
    {
        printf 'HAVE_%s=1\n' "${has[@]}"
        printf 'HAVE_%s=0\n' "${lacks[@]}"
        cat <<EOF
NEED_GNU_SOURCE=1
CC="$CC"
AR="$AR"
CFLAGS=-O2
LDFLAGS=-s
PREFIX=/usr
SBINDIR=/usr/bin
BIN_FROM_SBIN=.
MANDIR=/usr/share/man
MANPATH_BASE=/usr/share/man
MANPATH_DEFAULT=/usr/share/man
OSNAME=JinX
UTF8_LOCALE=C.UTF-8
BINM_PAGER=less
LN="ln -sf"
INSTALL_PROGRAM="install -m 755"
INSTALL_MAN="install -m 644"
EOF
    } > configure.local
    ./configure

    make -j"$JOBS"
    make DESTDIR="$DESTDIR" install

    # For those who write pages rather than read them.
    rm -rf "${DESTDIR:?}"/usr/bin/{demandoc,soelim} \
           "${DESTDIR:?}"/usr/share/man/man1/{demandoc,soelim}.1 \
           "${DESTDIR:?}"/usr/share/man/man5/mandoc.db.5 \
           "${DESTDIR:?}/usr/share/man/man7"
}

jinx_check() {
    jinx_check_program "$DESTDIR/usr/bin/mandoc" || return 1

    local out
    out="$("$QEMU" -L "$SYSROOT" "$DESTDIR/usr/bin/mandoc" -Tascii "$DESTDIR/usr/share/man/man1/man.1")"
    [[ "$out" == *'display manual pages'* ]] || { echo 'mandoc: did not format a page' >&2; return 1; }
}
