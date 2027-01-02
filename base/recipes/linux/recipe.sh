# shellcheck shell=bash
# The Linux kernel, built with LLVM=1.
#
# This recipe is deliberately unlike the others. The kernel is freestanding: it
# does not use the sysroot, does not link against glibc, and must NOT pick up
# the per-triple clang config that every userland recipe relies on. `make
# LLVM=1 ARCH=<arch>` handles cross-compilation on its own — clang is a native
# cross compiler, so no CROSS_COMPILE prefix is needed, which is exactly the
# simplification the all-LLVM decision was chosen for.
#
# What it installs:
#   /usr/lib/modules/<release>/...   kernel modules
#   /usr/lib/jinx/vmlinuz          the kernel image, for image assembly
#   /usr/lib/jinx/kernel-release   the version string, so later stages need
#                                    not re-derive it

RECIPE_SOURCE="linux"
RECIPE_DEPENDS=""

jinx_build() {
    local fragment="$RECIPE_DIR/config/jinx.config"

    # The kernel itself links against nothing, but its *host* tools do:
    # certs/extract-cert wants libcrypto and asks pkg-config for it. The driver
    # points pkg-config at the target sysroot, which on an arm64 build machine
    # producing an arm64 target is almost right — the host tool links happily
    # against JinX's libcrypto and then dies on an absolute path inside the
    # sysroot's libc.so linker script. Nothing in a kernel build wants the
    # target's pkg-config, so it is removed rather than redirected.
    unset PKG_CONFIG_SYSROOT_DIR PKG_CONFIG_LIBDIR

    # Out-of-tree (O=) because both architectures share one unpacked source.
    #
    # LLVM=1 selects clang plus the whole llvm-* binutils replacement set. The
    # kernel's build system is one of the few that genuinely wants LLVM=1 rather
    # than individual CC/LD assignments, and it is officially supported.
    local kmake=(make -C "$SRCDIR" O="$BUILDDIR" ARCH="$KERNEL_ARCH" LLVM=1)

    # The logo, white on black in 16 grays, from src/TopBar/src/Logo.svg. The
    # kernel wants its pictures as text.
    { echo 'P3'; echo '224 224'; echo 255
      tail -c $((224 * 224)) "$RECIPE_DIR/logo.pgm" | od -An -v -tu1 -w1 | awk '{ print $1, $1, $1 }'
    } > "$SRCDIR/drivers/video/logo/logo_linux_clut224.ppm"

    "${kmake[@]}" defconfig

    # merge_config.sh applies the fragment and reports anything the kernel
    # silently dropped — usually a symbol renamed between versions, which is
    # precisely the drift a full checked-in .config would hide.
    ( cd "$BUILDDIR" && "$SRCDIR/scripts/kconfig/merge_config.sh" -m .config "$fragment" )
    "${kmake[@]}" olddefconfig

    "${kmake[@]}" -j"$JOBS"
    "${kmake[@]}" -j"$JOBS" modules

    local release
    release="$("${kmake[@]}" -s kernelrelease)"

    # INSTALL_MOD_PATH=$DESTDIR/usr lands modules in /usr/lib/modules, which is
    # where a merged-/usr system expects them.
    "${kmake[@]}" INSTALL_MOD_PATH="$DESTDIR/usr" INSTALL_MOD_STRIP=1 modules_install

    # The kernel build leaves symlinks into the build and source trees; neither
    # exists on the target and both would dangle in the image.
    rm -f "$DESTDIR/usr/lib/modules/$release/build" \
          "$DESTDIR/usr/lib/modules/$release/source"

    install -d "$DESTDIR/usr/lib/jinx"
    local image
    case "$JINX_ARCH" in
        arm64)  image="$BUILDDIR/arch/arm64/boot/Image" ;;
        x86_64) image="$BUILDDIR/arch/x86/boot/bzImage" ;;
    esac
    [ -f "$image" ] || { echo "linux: no kernel image at $image" >&2; return 1; }

    install -m644 "$image" "$DESTDIR/usr/lib/jinx/vmlinuz"
    printf '%s\n' "$release" > "$DESTDIR/usr/lib/jinx/kernel-release"
    install -m644 "$BUILDDIR/.config" "$DESTDIR/usr/lib/jinx/kernel-config"

    echo "linux: built $release ($(du -h "$image" | cut -f1) image)"
}

jinx_check() {
    local release
    release="$(cat "$DESTDIR/usr/lib/jinx/kernel-release")"

    [ -s "$DESTDIR/usr/lib/jinx/vmlinuz" ] \
        || { echo 'linux: vmlinuz is missing or empty' >&2; return 1; }
    [ -d "$DESTDIR/usr/lib/modules/$release" ] \
        || { echo "linux: no modules directory for $release" >&2; return 1; }

    # The options this distribution cannot boot without. A defconfig change
    # upstream, or a symbol renamed between kernel versions, silently drops one
    # of these — and the failure then looks like a mysterious hang at boot.
    local config="$DESTDIR/usr/lib/jinx/kernel-config" missing=''
    local required=(
        CONFIG_VIRTIO_BLK CONFIG_VIRTIO_PCI     # the VM's disk
        CONFIG_BLK_DEV_SD CONFIG_USB_XHCI_PCI   # a USB stick
        CONFIG_USB_STORAGE CONFIG_USB_UAS
        CONFIG_BLK_DEV_NVME CONFIG_SATA_AHCI    # and the disks of a machine
        CONFIG_MMC_BLOCK CONFIG_MMC_SDHCI_PCI
        CONFIG_DRM_SIMPLEDRM                    # a screen without its driver
        CONFIG_DEVTMPFS_MOUNT                   # /dev before userspace
        CONFIG_CGROUPS CONFIG_SECCOMP_FILTER    # systemd will not start without
        CONFIG_DM_VERITY                        # the immutable base image
        CONFIG_EFI_STUB                         # how systemd-boot loads it
        CONFIG_EXT4_FS                          # the root filesystem, built in:
                                                # there is no initramfs to load
                                                # a module from
        CONFIG_BTRFS_FS                         # /data, and for the same
                                                # reason built in: /var lives
                                                # on it, so systemd needs it
                                                # before it could load anything
        CONFIG_BTRFS_FS_POSIX_ACL               # has no `default y` upstream,
                                                # unlike ext4's — and journald
                                                # sets an ACL on /var/log/journal
        CONFIG_INPUT_EVDEV                      # the Phase 4 compositor's only
                                                # route to a keyboard
        CONFIG_DRM_VIRTIO_GPU                   # and its only route to a screen
        CONFIG_LOGO_LINUX_CLUT224               # what is seen until then
        CONFIG_VT                               # no VTs, no seat0, no session
        CONFIG_EROFS_FS                         # what a .tdi distribution image
        CONFIG_BLK_DEV_LOOP                     # is, and how it gets mounted
        CONFIG_FS_VERITY                        # what seals an installed app
        CONFIG_DM_VERITY_VERIFY_ROOTHASH_SIG    # and who may seal the system
        CONFIG_DM_CRYPT CONFIG_CRYPTO_XTS       # an encrypted /data
        CONFIG_TCG_TPM CONFIG_TCG_TIS           # and the TPM that unlocks it
        CONFIG_TCG_CRB
        CONFIG_HIDRAW                           # FIDO2 keys
        CONFIG_NF_TABLES CONFIG_NF_TABLES_INET  # the firewall
        CONFIG_NFT_CT CONFIG_NFT_LIMIT CONFIG_IPV6
        CONFIG_IP_MULTIPLE_TABLES               # a private network for everything
        CONFIG_IPV6_MULTIPLE_TABLES
        CONFIG_KEY_DH_OPERATIONS                # what iwd reckons with
        CONFIG_CRYPTO_USER_API_SKCIPHER CONFIG_CRYPTO_CMAC
        CONFIG_SECURITY_LANDLOCK                # the application sandbox
        CONFIG_SECURITY_YAMA                    # nobody debugs the shell
    )
    for option in "${required[@]}"; do
        grep -qx "$option=y" "$config" || missing="$missing $option"
    done
    for option in CONFIG_WIREGUARD CONFIG_MAC80211 CONFIG_MAC80211_HWSIM CONFIG_TUN CONFIG_SND_VIRTIO CONFIG_SND_HDA_INTEL CONFIG_SND_USB_AUDIO CONFIG_BT CONFIG_BT_RFCOMM CONFIG_BT_HCIBTUSB CONFIG_BT_HCIVHCI CONFIG_UHID; do
        grep -qx "$option=m" "$config" || missing="$missing $option"
    done
    grep -q '^CONFIG_LSM=".*landlock.*yama' "$config" || missing="$missing CONFIG_LSM's landlock and yama"
    [ -z "$missing" ] || { echo "linux: kernel config lost:$missing" >&2; return 1; }
}
