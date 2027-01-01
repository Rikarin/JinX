#!/usr/bin/env bash
# build-base.sh <arm64|x86_64> [recipe...] — cross-build the base system.
#
# Executes the recipe contract documented in base/recipes/README.md: source each
# recipe.sh, resolve dependencies, build into a staging DESTDIR, then install
# that staging tree to two places.
#
#   $SYSROOT   headers, libraries and pkg-config files, so the *next* recipe can
#              link against what this one produced
#   $ROOTFS    what actually ships in the image
#
# Keeping those separate is what lets the image drop headers and static
# libraries later without breaking the build, and it means a recipe never has to
# know which of its outputs are for building versus for shipping.
#
# With no recipe names given, everything under base/recipes/ is built except the
# recipes marked RECIPE_OPTIONAL=1. $JINX_WITH names those to build as well.

# shellcheck source=../../toolchain/scripts/jinx-toolchain-lib.sh
. /usr/local/lib/jinx/scripts/jinx-toolchain-lib.sh

jinx_set_arch "${1:?usage: build-base.sh <arm64|x86_64> [recipe...]}"
shift

RECIPES_DIR="${JINX_RECIPES:-/usr/local/lib/jinx/recipes}"
# JinX's own programs, for the recipes that name them in RECIPE_SABLE.
PROGRAMS_DIR="${JINX_PROGRAMS:-/usr/local/lib/jinx/src}"
ROOTFS="${JINX_ROOTFS:-/opt/jinx/rootfs}/$TARGET_TRIPLE"

srcroot="$JINX_BUILD/src"
objroot="$JINX_BUILD/obj/$JINX_ARCH"
destroot="$JINX_BUILD/dest/$JINX_ARCH"
stampdir="$JINX_BUILD/stamps/$JINX_ARCH"
mkdir -p "$srcroot" "$objroot" "$destroot" "$stampdir"

# ---------------------------------------------------------------------------
# The rootfs uses the same merged-/usr layout as the sysroot.
# ---------------------------------------------------------------------------
#
# Note what is *not* created here: /var, /home and /root. The root filesystem
# is read-only, so those are symlinks onto the writable /data partition, and the
# jinx-system recipe installs them as such. A directory of the same name
# created here would be in the way when that recipe's staging tree is rsynced
# across, and rsync would refuse to replace it.
mkdir -p "$ROOTFS/usr/"{bin,lib,share,include} \
         "$ROOTFS/"{etc,run,proc,sys,dev,tmp,data,boot}
ln -sfn usr/bin "$ROOTFS/bin"
ln -sfn usr/bin "$ROOTFS/sbin"
ln -sfn usr/lib "$ROOTFS/lib"
ln -sfn bin     "$ROOTFS/usr/sbin"
[ "$JINX_ARCH" = 'x86_64' ] && ln -sfn usr/lib "$ROOTFS/lib64"
chmod 1777 "$ROOTFS/tmp"

# ---------------------------------------------------------------------------
# Recipe metadata.
#
# recipe.sh only *defines* things, so it is safe to source in a subshell purely
# to read its declarations — which is how dependencies are resolved without
# building anything.
# ---------------------------------------------------------------------------
recipe_field() {
    local name="$1" field="$2"
    (
        set +u
        # shellcheck disable=SC1090
        . "$RECIPES_DIR/$name/recipe.sh"
        printf '%s' "${!field}"
    )
}

all_recipes() {
    local dir
    for dir in "$RECIPES_DIR"/*/; do
        dir="${dir%/}"; dir="${dir##*/}"
        case "$dir" in _*) continue ;; esac   # _template and friends
        [ -f "$RECIPES_DIR/$dir/recipe.sh" ] && printf '%s\n' "$dir"
    done
}

# Depth-first topological sort. Small graphs, so clarity beats cleverness; a
# cycle is a bug in the recipes and should say so plainly rather than hang.
declare -A _visit_state=()
_order=()

resolve() {
    local name="$1" dep
    case "${_visit_state[$name]:-}" in
        done) return 0 ;;
        visiting) die "dependency cycle detected at recipe '$name'" ;;
    esac
    [ -f "$RECIPES_DIR/$name/recipe.sh" ] || die "no such recipe: $name"

    _visit_state[$name]=visiting
    for dep in $(recipe_field "$name" RECIPE_DEPENDS); do
        resolve "$dep"
    done
    _visit_state[$name]='done'
    _order+=("$name")
}

# ---------------------------------------------------------------------------
# Build environment handed to every recipe.
#
# Note what is absent: no --target, no --sysroot, no -rtlib, no -fuse-ld. The
# triple-prefixed clang driver and its config file supply all of that, so a
# recipe looks like an ordinary autotools/meson cross build.
# ---------------------------------------------------------------------------
export CC="$TARGET_TRIPLE-clang"
export CXX="$TARGET_TRIPLE-clang++"
# LD is deliberately NOT exported. Linking goes through the compiler driver, and
# packages that do consult $LD expect a real linker rather than a driver —
# libtool in particular mis-detects when handed one.
export AR=llvm-ar
export RANLIB=llvm-ranlib
export NM=llvm-nm
export STRIP=llvm-strip
export OBJCOPY=llvm-objcopy
export OBJDUMP=llvm-objdump
export READELF=llvm-readelf
export PKG_CONFIG_SYSROOT_DIR="$SYSROOT"
export PKG_CONFIG_LIBDIR="$SYSROOT/usr/lib/pkgconfig:$SYSROOT/usr/share/pkgconfig"
export CMAKE_TOOLCHAIN="/usr/local/share/jinx/cmake/$TARGET_TRIPLE.cmake"
export MESON_CROSS="/usr/local/share/jinx/meson/$TARGET_TRIPLE.ini"
export TARGET_TRIPLE KERNEL_ARCH SYSROOT ROOTFS

# ---------------------------------------------------------------------------
# The meson native file.
#
# A cross build occasionally asks pkg-config about the *build* machine —
# `dependency('wayland-scanner', native: true)` for the code generator,
# `dependency('hwdata', native: true)` for a table that gets compiled in. Meson
# resolves those with whatever PKG_CONFIG_LIBDIR is in the environment, and the
# line above points that at the target sysroot, which is right for everything
# else and exactly wrong here. The symptom is not an error: meson reports the
# dependency as "not found" and the project quietly falls back to a default
# path belonging to the build distribution.
#
# Meson takes the host machine's search path from the cross file, so restoring
# the container's own path in a native file separates the two cleanly. Recipes
# with a build-machine dependency pass --native-file "$MESON_NATIVE".
# ---------------------------------------------------------------------------
MESON_NATIVE="$JINX_BUILD/meson-native.ini"
export MESON_NATIVE
{
    printf '# Generated by build-base.sh — the build machine, not the target.\n'
    printf '[properties]\n'
    # PKG_CONFIG_SYSROOT_DIR is exported for the target and leaks into native
    # lookups the same way PKG_CONFIG_LIBDIR does. Meson only overrides it from
    # a machine file that names one, so the build machine has to say out loud
    # that its root is the root.
    printf "sys_root = '/'\n"
    printf "pkg_config_libdir = ['/usr/local/share/pkgconfig', '/usr/local/lib/pkgconfig'"
    # pkg-config's own compiled-in default, asked for with the cross settings
    # out of the way so it answers for the container.
    IFS=: read -ra _pc_dirs < <(
        env -u PKG_CONFIG_LIBDIR -u PKG_CONFIG_SYSROOT_DIR pkg-config --variable pc_path pkg-config
    )
    for _pc_dir in "${_pc_dirs[@]}"; do printf ", '%s'" "$_pc_dir"; done
    printf ']\n'
} > "$MESON_NATIVE"

# jinx_freeze_autotools [dir] — stop make from regenerating configure.
#
# Release tarballs ship pre-generated autotools output. If those files end up
# looking older than configure.ac, make helpfully re-runs aclocal/autoconf —
# which then needs the full autotools *plus* whatever third-party m4 macros the
# project uses. kmod wants gtk-doc.m4 that way, and carrying a documentation
# toolchain in a cross-build container to satisfy a rule that should never fire
# is the wrong trade. Touching the generated files to now settles it.
jinx_freeze_autotools() {
    local dir="${1:-$SRCDIR}"
    find "$dir" \( -name 'aclocal.m4' -o -name 'configure' -o -name 'config.h.in' \
                -o -name 'Makefile.in' -o -name '*.m4' \) -exec touch {} + 2>/dev/null || true
}

# Source preparation. The default is "apply patches/*.patch in sorted order
# with -p1", which covers almost everything; a recipe whose source needs
# something a diff expresses badly — deleting a vendored header, regenerating a
# build system — defines jinx_patch instead and gets that run in its place.
patch_recipe() {
    local name="$1" srcdir="$2"

    set +e
    (
        set -euo pipefail
        # shellcheck disable=SC1090
        . "$RECIPES_DIR/$name/recipe.sh"

        SRCDIR="$srcdir"
        RECIPE_DIR="$RECIPES_DIR/$name"
        export SRCDIR RECIPE_DIR

        if declare -F jinx_patch >/dev/null; then
            step 'patch: jinx_patch'
            jinx_patch
        else
            for patchfile in "$RECIPE_DIR/patches"/*.patch; do
                [ -e "$patchfile" ] || continue
                step "patch: ${patchfile##*/}"
                patch -d "$SRCDIR" -p1 < "$patchfile"
            done
        fi
    )
    local rc=$?
    set -e

    # A half-patched tree is worse than no tree: it is shared between both
    # architectures and would be reused as-is on the next run.
    [ "$rc" -eq 0 ] || { rm -rf "$srcdir"; die "patching recipe '$name' failed"; }
}

# jinx_merge_usr — fold sbin directories in the staging tree into /usr/bin.
#
# JinX has one binary directory. Upstreams that still separate "system"
# binaries install into $DESTDIR/usr/sbin or $DESTDIR/sbin regardless of
# --sbindir — shadow puts useradd there, systemd puts `init` there — and while
# install_recipe's rsync follows the rootfs symlink and puts them in the right
# place anyway, the staging tree, the per-recipe file list and the recipe's own
# jinx_check would all still describe a layout that does not ship. Calling
# this at the end of jinx_build keeps all four in agreement.
jinx_merge_usr() {
    local dir
    for dir in "$DESTDIR/sbin" "$DESTDIR/usr/sbin"; do
        [ -d "$dir" ] || continue
        install -d "$DESTDIR/usr/bin"
        find "$dir" -mindepth 1 -maxdepth 1 -exec mv -t "$DESTDIR/usr/bin/" {} +
        rmdir "$dir"
    done
}

# ---------------------------------------------------------------------------
# Sable, for the recipes that build our own programs (RECIPE_SABLE).
#
# Sable is given a standard triple and the sysroot, and finds in there what
# clang's driver would: GCC's start files and libgcc in lib/gcc/<that triple>.
# Ours are the toolchain's, under our own triple, so a link leads to them.
# ---------------------------------------------------------------------------
case "$(uname -m)" in aarch64) SABLE_SOURCE=sable-arm64 ;; *) SABLE_SOURCE=sable-x86_64 ;; esac
SABLE_TRIPLE="${TARGET_TRIPLE/-jinx-/-unknown-}"
export SABLE_TRIPLE

prepare_sable() {
    local compiler
    compiler="$(jinx-extract "$SABLE_SOURCE" "$srcroot")"
    export PATH="$compiler:$PATH"
    # Kept between the recipes and the builds, as the staging trees are: what
    # they share is compiled by the first that needs it, and found by its key.
    export SABLE_HOME="$JINX_BUILD/sable/$JINX_ARCH"
    # What it links with is up to Sable: $CC is set up for our triple.
    unset CC CXX
    mkdir -p "$SYSROOT/usr/lib/gcc"
    ln -sfn "$JINX_TOOLCHAIN/lib/gcc/$TARGET_TRIPLE" "$SYSROOT/usr/lib/gcc/$SABLE_TRIPLE"
}

# jinx_sable_packages <pin>=<repository>... — puts pinned packages where Sable
# keeps the ones it fetched from git, for a build without a network: a
# directory for each commit, under the repository's name and the start of its
# URL's sha256. The pin's version is that commit, and a program whose package.sb
# names another does not build.
jinx_sable_packages() {
    local package url name dir commit
    for package in "$@"; do
        url="${package#*=}"
        name="${url##*/}-$(printf '%s' "$url" | sha256sum | cut -c1-16)"
        dir="$SABLE_HOME/cache/git/checkouts/$name"
        commit="$(jinx-fetch --version "${package%%=*}")"
        [ ! -d "$dir/$commit" ] || continue
        mkdir -p "$dir"
        # Under its name only once it is whole.
        rm -rf "${dir:?}/.$commit"
        cp -R "$(jinx-extract "${package%%=*}" "$srcroot")" "$dir/.$commit"
        mv "$dir/.$commit" "$dir/$commit"
    done
}

# Builds a package for the target, linked to shared libraries, and says in which
# folder the result is. <package> [<option of sable build> ...]
sable_build() {
    local package="$1"; shift
    ( cd "$BUILDDIR/$package" && sable build --release --locked --offline --shared-libraries \
        --target "$SABLE_TRIPLE" --sysroot "$SYSROOT" "$@" ) >&2 || return 1
    local built="$BUILDDIR/$package/target/$SABLE_TRIPLE/release"
    # The directory has no triple where that is the build machine's own.
    [ -d "$built" ] || built="$BUILDDIR/$package/target/release"
    printf '%s\n' "$built"
}

# jinx_sable_libraries <package> <folder> — builds a package's library and those
# of all it depends on, and installs in the folder what the system does not have.
jinx_sable_libraries() {
    local built
    built="$(sable_build "$1")"
    install_sable_libraries "$built" "$2"
}

# <library>: whether jinx-libraries has it. One of another recipe's is used by two
# programs, and so is to be made by jinx-libraries: else it would depend on the
# order which of them has it.
system_has() {
    [ -e "$SYSROOT/usr/lib/$1" ] || return 1
    grep -qx "/usr/lib/$1" "$stampdir/jinx-libraries.files" \
        || die "$1 is another recipe's too: add its package to jinx-libraries"
}

# <folder with a build> <folder>: the libraries of it that jinx-libraries does
# not have.
install_sable_libraries() {
    local library
    for library in "$1"/lib*.so; do
        [ -e "$library" ] || continue
        system_has "${library##*/}" || install -D -m 755 "$library" "$2/${library##*/}"
    done
}

# jinx_sable_build <package> <program> — builds a program for the target and
# installs it in /usr/bin, and in /usr/lib the libraries that are its alone.
jinx_sable_build() {
    local built
    built="$(sable_build "$1" --bin "$2")"
    install -D -m 755 "$built/$2" "$DESTDIR/usr/bin/$2"
    install_sable_libraries "$built" "$DESTDIR/usr/lib"
}

# <package> <binary> [<binary> ...]: the same, as an application of the system's,
# from the package's Info.json, with its own libraries beside the program, where it
# looks first. What else the Info.json names, such as a program for previews, is
# among the others, and is taken from beside the first. The recipe depends on
# jinx-bundle, the program that packs it. It is signed when all are there
# (sign_applications).
jinx_sable_application() {
    local package="$1" binary="$2" built library other
    for other in "${@:3}"; do sable_build "$package" --bin "$other" > /dev/null; done
    built="$(sable_build "$package" --bin "$binary")"
    for library in "$built"/lib*.so; do
        [ ! -e "$library" ] || system_has "${library##*/}" || true
    done
    install -d "$DESTDIR/usr/lib/jinx/applications"
    "$QEMU" -L "$SYSROOT" "$SYSROOT/usr/bin/jinx-bundle" pack "$package" --unsigned \
        --program "$built/$binary" --system "$SYSROOT" --output "$DESTDIR/usr/lib/jinx/applications"
}

# jinx_check_program <binary> [<binary> ...] — that each is for the right
# machine, and that the libraries it needs are there.
jinx_check_program() {
    local binary machine header needed lib
    case "$JINX_ARCH" in arm64) machine=AArch64 ;; x86_64) machine=X86-64 ;; esac
    for binary in "$@"; do
        header="$(llvm-readelf --file-header "$binary")"
        [[ "$header" == *"$machine"* ]] \
            || { echo "${binary##*/}: wrong machine type" >&2; return 1; }

        needed="$(llvm-readelf --needed-libs "$binary" | grep '\.so')"
        for lib in $needed; do
            [ -e "$SYSROOT/usr/lib/$lib" ] || [ -e "$DESTDIR/usr/lib/$lib" ] || [ -e "${binary%/*}/$lib" ] \
                || { echo "${binary##*/}: needs $lib, which is not there" >&2; return 1; }
        done
    done
}

# What every program with a window is checked for: the same, and that it runs,
# up to where it finds no compositor. $1: the binary, $2: its identifier. What
# it reads is its input.
jinx_check_application() {
    local binary="$1" identifier="$2" said
    jinx_check_program "$binary" || return 1

    said="$(env -u WAYLAND_DISPLAY XDG_RUNTIME_DIR=/nonexistent HOME="$BUILDDIR" \
        "$QEMU" -L "$SYSROOT" "$binary" 2>&1 || true)"
    [[ "$said" == *"$identifier: no window: "* ]] \
        || { echo "$identifier: does not start: $said" >&2; return 1; }
}

build_recipe() {
    local name="$1"
    local stamp="$stampdir/$name.stamp"
    local destdir="$destroot/$name"

    local source_name depends
    source_name="$(recipe_field "$name" RECIPE_SOURCE)"
    depends="$(recipe_field "$name" RECIPE_DEPENDS)"

    # A recipe is rebuilt when anything it owns changes, or its pinned version
    # does. Everything it owns, not just recipe.sh: the kernel's config
    # fragment and a package's patches are inputs to the build in exactly the
    # same way, and hashing only the script means editing one of those changes
    # nothing at all — which is a long afternoon of wondering why.
    #
    # All but its promises: they are no input of the build, and are installed
    # each time (install_recipe), so that a new one does not compile a kernel.
    local key extra
    key="$(find "$RECIPES_DIR/$name" -type f ! -name promises.json -exec sha256sum {} + | sort | sha256sum | cut -d' ' -f1)"
    if [ -n "$source_name" ]; then
        key="$key $(jinx-fetch --version "$source_name")"
    fi
    # Sources the recipe fetches for itself. Three kinds of pin cannot be
    # expressed as RECIPE_SOURCE: one that differs per architecture, one whose archive has no
    # top-level directory for the driver to unpack into, and one that is not an
    # archive at all (the CA bundle is a single .pem). Those recipes call
    # jinx-fetch themselves — and their pinned versions still have to reach
    # the stamp, or bumping one would rebuild nothing.
    for extra in $(recipe_field "$name" RECIPE_EXTRA_SOURCES); do
        key="$key $extra=$(jinx-fetch --version "$extra")"
    done
    # Our own programs are inputs too, and so is the compiler.
    local programs program
    programs="$(recipe_field "$name" RECIPE_SABLE)"
    for program in $programs; do
        [ -f "$PROGRAMS_DIR/$program/package.sb" ] || die "recipe '$name': no program src/$program"
        key="$key $program=$(cd "$PROGRAMS_DIR/$program" && find . -type f -exec sha256sum {} + | sort | sha256sum | cut -d' ' -f1)"
    done
    [ -z "$programs" ] || key="$key sable=$(jinx-fetch --version "$SABLE_SOURCE")"
    # Skipping the *build* is safe; skipping the *install* is not.
    #
    # Stamps and staging trees live in a cache mount, but $SYSROOT and $ROOTFS
    # live in the image layer, which is empty every time the layer is rebuilt.
    # An up-to-date stamp therefore means "no need to compile", never "no need
    # to install" — so the install below runs unconditionally, from the staging
    # tree that persisted. If that tree is gone too, rebuild from scratch.
    if [ -f "$stamp" ] && [ "$(cat "$stamp")" = "$key" ] && [ -d "$destdir" ]; then
        printf '  %-18s up to date — reinstalling from staging\n' "$name"
        install_recipe "$name" "$destdir"
        return 0
    fi

    log "recipe: $name${source_name:+ ($source_name $(jinx-fetch --version "$source_name"))}"
    [ -n "$depends" ] && step "depends on: $depends"

    rm -rf "$destdir"
    mkdir -p "$destdir"

    # Source preparation happens outside the build subshell so that a failure
    # can clean up after itself — see the trap below.
    local srcdir=''
    if [ -n "$source_name" ]; then
        srcdir="$(jinx-extract "$source_name" "$srcroot")"

        # Patches are applied to the shared source tree, so they must happen
        # exactly once even though both architectures use that tree. The mark
        # says by which recipe: one patched by another starts afresh, or a new
        # patch would never reach a tree that a cache kept.
        local patched="${key%% *}"
        if [ -e "$srcdir/.jinx-patched" ] && [ "$(cat "$srcdir/.jinx-patched")" != "$patched" ]; then
            step "unpacking ${srcdir##*/} again for another recipe"
            rm -rf "$srcdir"
            srcdir="$(jinx-extract "$source_name" "$srcroot")"
        fi
        if [ ! -e "$srcdir/.jinx-patched" ]; then
            patch_recipe "$name" "$srcdir"
            printf '%s\n' "$patched" > "$srcdir/.jinx-patched"
        fi
    fi

    # Why the recipe subshell is not simply `if ! ( ... ); then`:
    #
    # bash ignores `set -e` for any command in a condition position, and that
    # suppression propagates *into* a subshell placed there — its own `set -e`
    # notwithstanding. A recipe whose `make` failed would therefore carry on to
    # `make install` and `jinx_check`, and be recorded as successful as long
    # as the last command happened to succeed. libxcrypt is what exposed this:
    # its link failed, install re-ran the same failing link, and only the
    # recipe's own check caught it.
    #
    # Running the subshell as a plain command with errexit temporarily off in
    # the parent keeps the failure where it belongs — at the command that
    # failed — while still letting this function handle it.
    set +e
    (
        set -euo pipefail
        # shellcheck disable=SC1090
        . "$RECIPES_DIR/$name/recipe.sh"

        # A host-only recipe builds a tool that runs on the *build* machine, so
        # every cross setting the driver exported above is wrong for it. The
        # variables are reset rather than merely unset: an autotools build that
        # finds no $CC picks `cc` anyway, but one that finds a stale
        # PKG_CONFIG_LIBDIR silently searches the target's sysroot and links a
        # host tool against aarch64 libraries.
        if [ "${RECIPE_HOST_ONLY:-}" = '1' ]; then
            export CC=cc CXX=c++ AR=ar RANLIB=ranlib NM=nm STRIP=strip \
                   OBJCOPY=objcopy OBJDUMP=objdump READELF=readelf
            unset PKG_CONFIG_SYSROOT_DIR PKG_CONFIG_LIBDIR
            unset CMAKE_TOOLCHAIN MESON_CROSS
        fi

        # Empty for a synthetic recipe, which assembles its output from the
        # sysroot rather than from an upstream tarball.
        SRCDIR="$srcdir"
        BUILDDIR="$objroot/$name"
        DESTDIR="$destdir"
        # Recipes that carry auxiliary files — a kernel config fragment, a unit
        # file, a default configuration — need to find them.
        RECIPE_DIR="$RECIPES_DIR/$name"
        rm -rf "$BUILDDIR"
        mkdir -p "$BUILDDIR"
        export SRCDIR BUILDDIR DESTDIR RECIPE_DIR

        cd "$BUILDDIR"
        for program in $programs; do cp -R "$PROGRAMS_DIR/$program" .; done
        if [ -n "$programs" ]; then prepare_sable; fi
        jinx_build

        if declare -F jinx_check >/dev/null; then
            step 'running recipe checks'
            # A program's own libraries are not in the sysroot yet.
            if [ -n "$programs" ]; then export QEMU_SET_ENV="LD_LIBRARY_PATH=$DESTDIR/usr/lib"; fi
            jinx_check
        fi
    )
    local rc=$?
    set -e

    if [ "$rc" -ne 0 ]; then
        # A failed build can leave the *shared* source tree half-mutated —
        # autotools rewriting ltmain.sh while aclocal.m4 still comes from the
        # tarball is the case that motivated this, and it produces a libtool
        # version-mismatch on every subsequent run. Since the tree is shared
        # between architectures and reused across runs, discard it so the next
        # attempt starts from the verified tarball instead of inheriting the
        # wreckage of this one.
        if [ -n "$srcdir" ]; then
            step "discarding possibly-contaminated source tree ${srcdir##*/}"
            rm -rf "$srcdir"
        fi
        die "recipe '$name' failed"
    fi

    # Record what this recipe produced. Cheap, and the first question when two
    # recipes fight over a file is "who installed it".
    ( cd "$destdir" && find . \( -type f -o -type l \) | sed 's|^\.||' | sort ) \
        > "$stampdir/$name.files"
    step "built $(wc -l < "$stampdir/$name.files") file(s)"

    install_recipe "$name" "$destdir"
    printf '%s' "$key" > "$stamp"
}

# Into the sysroot (so later recipes can link against it) and into the rootfs
# (so it ships). rsync keeps symlinks and permissions intact.
#
# RECIPE_ROOTFS_ONLY exists for the one case where those two destinations
# genuinely disagree: configuration that ships but that nothing builds against.
# jinx-system installs /var as a symlink onto the writable partition, and the
# sysroot has a real /var that later recipes install into — copying one over
# the other would either fail or quietly break the rest of the build.
#
# --keep-dirlinks is what makes merged /usr work without every recipe having to
# know about it. Plenty of upstreams install "system" binaries into /usr/sbin —
# systemd puts `init` there, and the kernel's first exec depends on finding it —
# while the rootfs has /usr/sbin as a symlink to bin. Without -K rsync would
# replace that symlink with a real directory and quietly unmerge /usr; with it,
# the install follows the symlink and lands in /usr/bin, which is where a
# merged-/usr system wanted it in the first place.
install_recipe() {
    local name="$1" destdir="$2"

    # A host-only recipe produces a tool for the build container and nothing
    # for the target, so neither destination applies: it installs into the
    # container itself. wayland-scanner is the case this exists for. Building
    # it from the same pinned tarball as the target library — rather than
    # taking Debian's — is the point: the scanner emits C that is compiled
    # into target binaries, so a host package would be an unpinned input to
    # every Wayland component in the image.
    if [ "$(recipe_field "$name" RECIPE_HOST_ONLY)" = '1' ]; then
        rsync -a "$destdir/" /
        return 0
    fi

    if [ "$(recipe_field "$name" RECIPE_ROOTFS_ONLY)" != '1' ]; then
        rsync -aK "$destdir/" "$SYSROOT/"
    fi
    rsync -aK "$destdir/" "$ROOTFS/"

    # What this component promises of a running system, for jinx-conformance.
    if [ -f "$RECIPES_DIR/$name/promises.json" ]; then
        install -D -m 644 "$RECIPES_DIR/$name/promises.json" \
                          "$ROOTFS/usr/lib/jinx/conformance/$name.json"
    fi
}

# ---------------------------------------------------------------------------
# Go.
# ---------------------------------------------------------------------------
requested=("$@")
if [ "${#requested[@]}" -eq 0 ]; then
    while IFS= read -r name; do
        [ "$(recipe_field "$name" RECIPE_OPTIONAL)" = '1' ] || requested+=("$name")
    done < <(all_recipes)
    # shellcheck disable=SC2206  # a list of names, split on purpose
    requested+=(${JINX_WITH:-})
fi

for name in "${requested[@]}"; do resolve "$name"; done

log "Building ${#_order[@]} recipe(s) for $JINX_ARCH"
step "order: ${_order[*]}"
step "rootfs: $ROOTFS"

for name in "${_order[@]}"; do
    build_recipe "$name"
done

# ---------------------------------------------------------------------------
# The mutable directories.
#
# /var, /home and friends end up as symlinks onto /data, the only writable
# partition. But recipes install into /var perfectly legitimately — systemd
# wants /var/lib/systemd, dbus wants /var/lib/dbus — and a directory that
# arrives that way cannot simply be deleted: those files have to exist on the
# running system.
#
# So they become *factory* content, stored under /usr/share/factory/data, which
# is part of the immutable image and seeded into the data partition when the
# image is assembled. That is systemd's own convention for this problem, and it
# is the difference between a shipped file being present at first boot and
# being silently shadowed the moment /data is mounted.
#
# This is the driver's job rather than a recipe's for the same reason the
# merged-/usr skeleton above is: it is a property of the layout, and it has to
# happen after every recipe has had its say.
# ---------------------------------------------------------------------------
log 'Finalizing the rootfs layout'
factory="$ROOTFS/usr/share/factory/data"
mkdir -p "$factory"
for dir in var home root srv opt Applications; do
    if [ -d "$ROOTFS/$dir" ] && [ ! -L "$ROOTFS/$dir" ]; then
        mkdir -p "$factory/$dir"
        rsync -a "$ROOTFS/$dir/" "$factory/$dir/"
        rm -rf "${ROOTFS:?}/$dir"
        step "/$dir was installed into — relocated to the factory image ($(du -sh "$factory/$dir" | cut -f1))"
    fi
    ln -sfn "data/$dir" "$ROOTFS/$dir"
done

# ---------------------------------------------------------------------------
# The signature of the system's applications, and the root that the image trusts.
#
# Here and not in their recipes: a recipe's result is kept from one build to the
# next, and one that is signed would outlive the authority that this image trusts.
#
# Who signs is given to the build as secrets (scripts/build.sh --signing). Else it
# is an authority of this image's alone, whose keys are in memory while this runs
# and nowhere after it: nobody can sign anything else that the image trusts.
# ---------------------------------------------------------------------------
sign_applications() {
    local identity=/run/jinx-signing made='' pki="$ROOTFS/usr/share/jinx/pki"
    local tool=("$QEMU" -L "$ROOTFS" "$ROOTFS/usr/bin/jinx-bundle")
    [ -d "$ROOTFS/usr/lib/jinx/applications" ] || return 0
    log 'Signing the applications'
    if [ ! -s "$identity/developer.key" ]; then
        made="$(mktemp -d /dev/shm/jinx-signing.XXXXXX)"
        identity="$made/identity"
        "${tool[@]}" identity "$identity" --name 'JinX' --organization 'This image' > /dev/null
        step 'by an authority of this image alone, whose keys are not kept'
    fi
    rm -rf "$pki"
    install -D -m 644 "$identity/root.pem" "$pki/roots/jinx.pem"
    "${tool[@]}" sign --system --identity "$identity" --architecture "$JINX_ARCH" "$ROOTFS"/usr/lib/jinx/applications/*.app
    [ -z "$made" ] || rm -rf "$made"
}
sign_applications

# ---------------------------------------------------------------------------
# The index of the manual, which man, apropos and whatis read. It covers the
# pages of every recipe, and the running system has nowhere to write it.
#
# Section 3 goes first: it is about calling C libraries, and the image has no
# compiler. ncurses alone would bring 770 kB of it.
# ---------------------------------------------------------------------------
rm -rf "$ROOTFS/usr/share/man/man3"
if [ -x "$ROOTFS/usr/bin/makewhatis" ]; then
    log 'Indexing the manual'
    "$QEMU" -L "$ROOTFS" "$ROOTFS/usr/bin/makewhatis" "$ROOTFS/usr/share/man"
fi

# ---------------------------------------------------------------------------
# The list of what zsh completes, and by which function, for all that the
# recipes installed. Without it the first shell of each user would be a second
# or more in making one (/etc/zshrc reads this one and looks no further).
# ---------------------------------------------------------------------------
if [ -x "$ROOTFS/usr/bin/zsh" ]; then
    log 'Listing what zsh completes'
    share="$ROOTFS/usr/share/zsh"
    # shellcheck disable=SC2016  # for zsh
    "$QEMU" -L "$ROOTFS" "$ROOTFS/usr/bin/zsh" -fc '
        module_path=($1/usr/lib/zsh/*(/N)) fpath=($1/usr/share/zsh/site-functions $1/usr/share/zsh/functions/**/*(/N))
        autoload -Uz compinit && compinit -u -d $1/usr/share/zsh/zcompdump' _ "$ROOTFS"
    chmod 644 "$share/zcompdump"
    [ -s "$share/zcompdump" ] || die 'zsh wrote no list of its completions'
fi

log "Base build complete for $JINX_ARCH: $(du -sh "$ROOTFS" | cut -f1) in $ROOTFS"
