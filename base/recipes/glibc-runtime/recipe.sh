# shellcheck shell=bash
# glibc, as shipped rather than as built.
#
# glibc is built in Phase 1 because the cross toolchain cannot exist without it,
# so there is nothing to compile here. What this recipe does is decide which
# parts of that install belong on the running system: the dynamic loader and the
# shared libraries, but none of the headers, static archives or build-time
# machinery that only matter inside the build container.
#
# Everything else in the base depends on this, so it sorts first.

RECIPE_SOURCE=""          # synthetic: assembled from the sysroot
RECIPE_DEPENDS=""

# The languages whose locales there are, with every region glibc has for them:
# those a Mac can be set to. docs/design.md says what they cost.
LANGUAGES='ar ca cs da de el en es fi fr he hi hr hu id it ja ko ms nb nl pl pt
           ro ru sk sl sv th tr uk vi zh'

jinx_build() {
    install -d "$DESTDIR/usr/lib" "$DESTDIR/usr/bin" "$DESTDIR/etc"

    # The loader and the shared libraries. -P keeps the soname symlinks as
    # symlinks instead of duplicating multi-megabyte files.
    for lib in "$SYSROOT"/usr/lib/ld-linux-*.so.* \
               "$SYSROOT"/usr/lib/lib*.so.[0-9]*; do
        [ -e "$lib" ] || continue
        case "${lib##*/}" in
            # Shipped by llvm-runtime instead — see that recipe for why the
            # C++ stack is deliberately kept separate from libc.
            libc++*|libunwind*|libstdc++*|libgcc_s*|libatomic*|libgomp*) continue ;;
        esac
        cp -P "$lib" "$DESTDIR/usr/lib/"
    done

    # Resolve the soname symlinks that live alongside them (libm.so.6 -> ...).
    for link in "$SYSROOT"/usr/lib/lib*.so.[0-9]; do
        [ -L "$link" ] && cp -P "$link" "$DESTDIR/usr/lib/"
    done

    # A handful of glibc's own programs are genuinely useful on the system.
    for prog in ldd getent locale iconv; do
        [ -e "$SYSROOT/usr/bin/$prog" ] && cp -P "$SYSROOT/usr/bin/$prog" "$DESTDIR/usr/bin/"
    done

    _locales

    # ld.so.conf exists so the loader does not warn; the merged-/usr layout
    # means there is nothing extra to add to it.
    printf '# JinX uses a merged /usr; no additional library paths.\n' \
        > "$DESTDIR/etc/ld.so.conf"

    # Minimal NSS configuration. Without this, getpwnam() fails and systemd
    # cannot resolve the users its units run as. The image's own accounts are in
    # files, and people are systemd's user records, on /data (jinx-accounts). A
    # group's members may be in both. Names that end in .local are Avahi's (nss-mdns), and
    # are asked of nobody else.
    cat > "$DESTDIR/etc/nsswitch.conf" <<'EOF'
passwd:     files systemd
group:      files [SUCCESS=merge] systemd
shadow:     files systemd
gshadow:    files systemd
hosts:      files myhostname mdns_minimal [NOTFOUND=return] dns
networks:   files
protocols:  files
services:   files
ethers:     files
rpc:        files
EOF
}

# The locales that are to be there, by the names they are asked for.
_locale_names() {
    local language file name
    echo C.UTF-8
    for language in $LANGUAGES; do
        for file in "$SYSROOT/usr/share/i18n/locales/${language}"_*; do
            name="${file##*/}"
            # What follows an @ is written after the encoding, and the euro is
            # in UTF-8 anyway.
            case "$name" in
                *@euro) ;;
                *@*)    echo "${name%%@*}.UTF-8@${name#*@}" ;;
                *)      echo "$name.UTF-8" ;;
            esac
        done
    done
}

# One folder each, and no archive, which every program would map whole. C.UTF-8
# is what /etc/profile names, and the others are for who sets LANG.
_locales() {
    local folder="$DESTDIR/usr/lib/locale" file sum
    local -A first=()
    install -d "$folder"
    export QEMU SYSROOT DESTDIR I18NPATH="$SYSROOT/usr/share/i18n"
    # shellcheck disable=SC2016  # for the shell that xargs starts
    _locale_names | xargs -P "$JOBS" -I{} bash -c '
        source="$1"; source="${source/.UTF-8/}"
        "$QEMU" -L "$SYSROOT" "$SYSROOT/usr/bin/localedef" --no-archive --no-hard-links \
            --prefix="$DESTDIR" -i "$source" -f UTF-8 "$1"' _ {}

    # Most regions sort as their language does, and that is nearly all there is to
    # a locale. Links by name, for a hard link is lost when the file is copied.
    while read -r sum file; do
        if [ -n "${first[$sum]:-}" ]; then
            ln -sfr "${first[$sum]}" "$file"
        else
            first[$sum]="$file"
        fi
    done < <(find "$folder" -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum)
}

jinx_check() {
    # The loader is the one file whose absence turns every dynamic binary in
    # the image into "No such file or directory", which is a famously
    # misleading way to discover it is missing.
    ls "$DESTDIR"/usr/lib/ld-linux-*.so.* >/dev/null \
        || { echo "glibc-runtime: no dynamic loader in the rootfs" >&2; return 1; }
    [ -e "$DESTDIR/usr/lib/libc.so.6" ] \
        || { echo "glibc-runtime: libc.so.6 missing" >&2; return 1; }
    [ -s "$DESTDIR/usr/lib/locale/C.utf8/LC_CTYPE" ] \
        || { echo "glibc-runtime: no C.UTF-8 locale" >&2; return 1; }

    # Each of them is whole, and is what it is called: glibc says nothing of a
    # locale it cannot load, and goes by C.
    local name said
    while read -r name; do
        name="${name/UTF-8/utf8}"
        [ -s "$DESTDIR/usr/lib/locale/$name/LC_COLLATE" ] && [ -s "$DESTDIR/usr/lib/locale/$name/LC_MESSAGES/SYS_LC_MESSAGES" ] \
            || { echo "glibc-runtime: the locale $name is not there" >&2; return 1; }
    done < <(_locale_names)
    for name in cs_CZ=ledna sv_SE=januari ja_JP=1月; do
        said="$("$QEMU" -L "$SYSROOT" -E LOCPATH="$DESTDIR/usr/lib/locale" -E LC_ALL="${name%=*}.UTF-8" \
            "$SYSROOT/usr/bin/locale" mon)"
        [[ "$said" == "${name#*=};"* ]] \
            || { echo "glibc-runtime: ${name%=*} calls January '${said%%;*}'" >&2; return 1; }
    done
}
