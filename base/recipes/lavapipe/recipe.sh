# shellcheck shell=bash
# lavapipe: Vulkan for a machine without a GPU, from Mesa.
#
# An application that draws with Vulkan needs a driver to start at all. This one
# compiles shaders to machine code and draws on the processor. It brings LLVM along,
# which is most of its size, so it is apart from base/recipes/mesa, whose GL every
# image has: one Vulkan driver, one window system, and no GL.
#
# ---------------------------------------------------------------------------
# The llvm-config problem, which is the interesting part of this recipe
# ---------------------------------------------------------------------------
#
# Mesa finds LLVM by running `llvm-config` and believing what it says. In a
# cross build there are two of them and both answers are wrong:
#
#   the container's        right architecture to *run*, wrong everything else —
#                          it reports /opt/jinx/toolchain, which is the build
#                          machine's LLVM, and Mesa would link the image against it
#   the sysroot's          right answers, wrong machine — it is a target binary
#                          and the build machine cannot execute it
#
# Meson searches the machine file first and PATH second, so leaving this alone
# means silently getting the first one. The shim below is the third option: run
# the *target's* llvm-config under qemu-user, then rewrite the /usr paths it
# reports into sysroot paths, which is precisely the translation a cross build
# needs and the only thing the target binary gets wrong. It is handed to meson
# through a second cross file rather than by putting it on PATH, so that the
# substitution is visible in the build log instead of being a search-order
# accident.

# Not built unless asked for, with scripts/build.sh --with-lavapipe.
RECIPE_OPTIONAL=1
RECIPE_SOURCE="mesa"
RECIPE_DEPENDS="glibc-runtime llvm-runtime llvm-target libdrm wayland \
                wayland-protocols glslang expat zlib zstd"

jinx_build() {
    local qemu
    case "$JINX_ARCH" in
        arm64)  qemu='qemu-aarch64-static' ;;
        x86_64) qemu='qemu-x86_64-static'  ;;
        *) echo "lavapipe: unknown architecture '$JINX_ARCH'" >&2; return 1 ;;
    esac

    # See the header. Bash rather than sh for pipefail: without it the shim
    # reports success when llvm-config segfaults under emulation, and meson
    # reads an empty --libs as "LLVM has no components".
    local shim="$BUILDDIR/jinx-llvm-config"
    cat > "$shim" <<SHIM
#!/usr/bin/env bash
set -o pipefail
"$qemu" -L "$SYSROOT" "$SYSROOT/usr/bin/llvm-config" "\$@" | sed 's|/usr/|$SYSROOT/usr/|g'
SHIM
    chmod +x "$shim"

    # Prove it before meson depends on it: a shim that cannot run produces a
    # "LLVM not found" three hundred lines into a configure log.
    local reported
    reported="$("$shim" --version)" \
        || { echo 'lavapipe: the llvm-config shim does not run — is qemu-user present?' >&2; return 1; }
    echo "==> target llvm-config reports $reported"

    cat > "$BUILDDIR/llvm-cross.ini" <<INI
[binaries]
llvm-config = '$shim'
INI

    meson setup "$BUILDDIR" "$SRCDIR" \
        --cross-file "$MESON_CROSS" \
        --cross-file "$BUILDDIR/llvm-cross.ini" \
        --native-file "$MESON_NATIVE" \
        --prefix=/usr \
        --buildtype=release \
        \
        `# One driver, and gallium-drivers is deliberately empty. The swrast` \
        `# Vulkan driver *is* the llvmpipe rasterizer with a Vulkan frontend` \
        `# on it, and Mesa's own meson knows that: with_any_llvmpipe is` \
        `# "gallium llvmpipe OR swrast vk", so naming llvmpipe here as well` \
        `# would add a Gallium GL driver that nothing in this image can reach.` \
        -Dgallium-drivers=[] \
        -Dvulkan-drivers=swrast \
        -Dllvm=enabled \
        -Dshared-llvm=enabled \
        \
        `# No GL, which base/recipes/mesa installs.` \
        -Dopengl=false \
        -Dgles1=disabled \
        -Dgles2=disabled \
        -Degl=disabled \
        -Dglx=disabled \
        -Dglvnd=disabled \
        -Dgbm=disabled \
        \
        `# One window system, for the loader's reason: there is no X server.` \
        -Dplatforms=wayland \
        \
        `# Everything optional, answered. Left on auto these follow whatever` \
        `# happens to be in the sysroot when this recipe runs.` \
        -Dvideo-codecs=[] \
        -Dgallium-va=disabled \
        -Dgallium-rusticl=false \
        -Dlibunwind=disabled \
        -Dlmsensors=disabled \
        -Dvalgrind=disabled \
        -Dzstd=enabled \
        -Dbuild-tests=false

    meson compile -C "$BUILDDIR" -j "$JOBS"
    DESTDIR="$DESTDIR" meson install -C "$BUILDDIR" --no-rebuild
}

jinx_check() {
    local icd="$DESTDIR/usr/share/vulkan/icd.d"
    local manifest
    manifest="$(find "$icd" -name 'lvp_icd.*.json' -print -quit 2>/dev/null)"
    [ -n "$manifest" ] \
        || { echo 'lavapipe: no lavapipe ICD manifest — the loader would find no driver' >&2; return 1; }

    # The manifest names the library by a path the *target* resolves, so the
    # check is that the named file exists in the staging tree, not that some
    # libvulkan_lvp.so does.
    local named
    named="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["ICD"]["library_path"])' "$manifest")"
    case "$named" in
        /*) named="$DESTDIR$named" ;;
        *)  named="$icd/$named" ;;
    esac
    [ -e "$named" ] \
        || { echo "lavapipe: the ICD manifest names $named, which was not installed" >&2; return 1; }

    # ⚠ The failure this recipe exists to prevent. If the llvm-config shim had
    # not worked, meson would have found the *container's* LLVM and linked
    # lavapipe against a build-machine library — which produces a driver that
    # loads on the developer's machine and not in the image.
    llvm-readelf --dynamic "$named" | grep -q 'libLLVM' \
        || { echo "lavapipe: $named does not link libLLVM — lavapipe was built without a JIT" >&2; return 1; }

    local want
    case "$JINX_ARCH" in
        arm64)  want='AArch64' ;;
        x86_64) want='X86-64'  ;;
    esac
    llvm-readelf --file-header "$named" | grep -q "$want" \
        || { echo "lavapipe: $named is not $want" >&2; return 1; }

    # It would be installed over the one of base/recipes/mesa.
    if [ -e "$DESTDIR/usr/lib/libGL.so.1" ] || [ -e "$DESTDIR/usr/lib/libEGL.so.1" ]; then
        echo 'lavapipe: a GL library was installed, which mesa has' >&2
        return 1
    fi
}
