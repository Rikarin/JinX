#!/usr/bin/env bash
# base-sanity.sh <arm64|x86_64> — check the cross-built rootfs without booting it.
#
# The Phase 2 exit criterion is a boot to a login prompt, and that needs QEMU.
# This covers the failures that are cheap to detect and expensive to debug from
# a serial console: wrong machine type, a binary whose interpreter is missing,
# an unresolvable shared library.

# shellcheck source=../../toolchain/scripts/jinx-toolchain-lib.sh
. /usr/local/lib/jinx/scripts/jinx-toolchain-lib.sh

jinx_set_arch "${1:?usage: base-sanity.sh <arm64|x86_64>}"

ROOTFS="${JINX_ROOTFS:-/opt/jinx/rootfs}/$TARGET_TRIPLE"
failures=0

case "$JINX_ARCH" in
    arm64)  expect_machine='AArch64'; loader='ld-linux-aarch64.so.1' ;;
    x86_64) expect_machine='X86-64';  loader='ld-linux-x86-64.so.2'  ;;
esac

log "Base rootfs sanity — $JINX_ARCH ($ROOTFS)"

fail() { printf '  \033[1;31mFAIL\033[0m %s\n' "$*"; failures=$((failures + 1)); }
pass() { printf '  \033[1;32mok\033[0m   %s\n' "$*"; }

# --- Layout ---------------------------------------------------------------
log 'Filesystem layout'
for path in bin sbin lib usr/bin usr/lib etc; do
    [ -e "$ROOTFS/$path" ] && pass "$path" || fail "$path is missing"
done
[ -L "$ROOTFS/bin" ] && pass 'merged /usr (bin is a symlink)' || fail '/bin is not a symlink — merged /usr is broken'

# --- The dynamic loader ---------------------------------------------------
log 'Dynamic loader'
if [ -e "$ROOTFS/usr/lib/$loader" ]; then
    pass "$loader"
else
    fail "$loader missing — every dynamic binary would fail with a misleading 'No such file or directory'"
fi

# --- Every shipped ELF is the right machine, and its needs are satisfiable --
log 'Executables and libraries'

# An index of every shared object in the rootfs, by soname. Not just
# /usr/lib: systemd installs libsystemd-shared-257.so into /usr/lib/systemd and
# finds it through a RUNPATH, and a check that only looked in the default
# library path would call every systemd binary broken.
declare -A available=()
while IFS= read -r lib; do
    available["${lib##*/}"]=1
done < <(find "$ROOTFS" -name '*.so' -o -name '*.so.*')

checked=0
while IFS= read -r binary; do
    # Only ELF objects.
    [ "$(head -c 4 "$binary" | od -An -tx1 | tr -d ' \n')" = '7f454c46' ] || continue

    header="$(llvm-readelf --file-header "$binary" 2>/dev/null || true)"
    [ -n "$header" ] || continue
    checked=$((checked + 1))

    machine="$(printf '%s\n' "$header" | awk -F: '/Machine:/ {gsub(/^ +/, "", $2); print $2}')"
    case "$machine" in
        *"$expect_machine"*) ;;
        *) fail "${binary#"$ROOTFS"}: built for '$machine', expected $expect_machine"; continue ;;
    esac

    # Every NEEDED library must exist in the rootfs. This is what catches a
    # recipe that linked against something only present in the build container.
    while IFS= read -r needed; do
        [ -n "$needed" ] || continue
        [ -n "${available[$needed]:-}" ] \
            || fail "${binary#"$ROOTFS"}: needs $needed, which is not in the rootfs"
    done < <(llvm-readelf --dynamic "$binary" 2>/dev/null | awk '/NEEDED/ {print $NF}' | tr -d '[]' || true)
done < <(find "$ROOTFS" \( -type f -perm -u+x \) -o \( -type f -name '*.so*' \) | sort)
pass "$checked ELF object(s) are $expect_machine with all NEEDED libraries present"

# --- /bin/sh actually runs ------------------------------------------------
log 'Shell'
if [ -e "$ROOTFS/usr/bin/sh" ]; then
    if out="$("$QEMU" -L "$ROOTFS" "$ROOTFS/usr/bin/sh" -c 'echo shell-works' 2>&1)" \
       && [ "$out" = 'shell-works' ]; then
        pass '/bin/sh runs in the rootfs'
    else
        fail "/bin/sh did not run: $out"
    fi
else
    fail '/bin/sh is missing'
fi

# --- The boot path, end to end -------------------------------------------
# These are the assertions no single recipe can make, because each one spans
# two of them: the shell named in /etc/passwd is installed by a different
# recipe from the one that names it, and the kernel knows nothing about the
# init it will exec.
log 'Boot path'
for essential in usr/lib/systemd/systemd usr/bin/login usr/bin/agetty \
                 usr/lib/jinx/vmlinuz etc/fstab etc/passwd etc/shadow; do
    [ -e "$ROOTFS/$essential" ] && pass "$essential" || fail "$essential is missing"
done

if [ -e "$ROOTFS/etc/passwd" ]; then
    root_shell="$(awk -F: '$1 == "root" { print $7 }' "$ROOTFS/etc/passwd")"
    if [ -x "$ROOTFS$root_shell" ]; then
        pass "root's shell ($root_shell) is installed"
    else
        fail "root's shell is $root_shell, which is not in the rootfs — login would succeed and then fail"
    fi
fi

# The same for the user account, whose shell is zsh.
user_shell="$(awk -F: '$3 == 1000 { print $7 }' "$ROOTFS/etc/passwd" 2>/dev/null || true)"
if [ -n "$user_shell" ] && [ -x "$ROOTFS$user_shell" ]; then
    pass "the user's shell ($user_shell) is installed"
else
    fail "the user's shell is '$user_shell', which is not in the rootfs"
fi

# What a login shell calls: the start files (jinx-system), and zsh's completion
# functions for the programs of the image. One that is missing is a completion
# that stays empty, or "command not found" over the line being typed. After a
# bump of zsh, look for new ones: `$(name ...)`, `| name`, `_call_program`.
missing=''
for program in awk cat chown column cut date dbus-send df findmnt getent grep \
               head id ip locale ls lsblk man mkdir modinfo ps readlink sed \
               sort systemctl uname xz; do
    [ -x "$ROOTFS/usr/bin/$program" ] || missing="$missing $program"
done
[ -z "$missing" ] && pass "a login shell has every program it calls" \
    || fail "a login shell or its completion calls these, which are missing:$missing"

# What is typed there every day.
missing=''
for program in curl find less tar top uptime vi vim whatis xargs; do
    [ -x "$ROOTFS/usr/bin/$program" ] || missing="$missing $program"
done
[ -z "$missing" ] && pass 'the everyday tools are installed' \
    || fail "missing from the everyday tools:$missing"

# build-base.sh makes it when all pages are there. Without it man warns at every
# page, and apropos finds nothing.
[ -s "$ROOTFS/usr/share/man/mandoc.db" ] && pass 'the manual has its index' \
    || fail 'usr/share/man/mandoc.db is missing or empty'

# So that a shell starts at once, and that it knows our own commands.
missing=''
for program in open jinx-beacon jinx-bundle jinx-conformance jinx-settings sudo systemctl; do
    grep -qE "^'$program' '_" "$ROOTFS/usr/share/zsh/zcompdump" 2>/dev/null || missing="$missing $program"
done
[ -z "$missing" ] && pass 'zsh has its list of completions, with our commands in it' \
    || fail "zsh's list of completions does not know:$missing"

# One page of each recipe that has to do something of its own to install them.
missing=''
for page in man1/openssl.1 man1/passwd.1 man1/tput.1 man1/zsh.1 man8/btrfs.8 \
            man8/ip.8; do
    [ -s "$ROOTFS/usr/share/man/$page" ] || missing="$missing $page"
done
[ -z "$missing" ] && pass 'the manual has the pages of the other tools' \
    || fail "missing from the manual:$missing"

# /var, /home and /root are symlinks onto the writable partition. If one of
# them is a real directory, some recipe installed into it and that content will
# be shadowed the moment /data is mounted.
for link in var home root; do
    if [ -L "$ROOTFS/$link" ]; then
        pass "/$link points at $(readlink "$ROOTFS/$link")"
    else
        fail "/$link is not a symlink onto /data — it would be shadowed at boot"
    fi
done

# --- The graphics stack ---------------------------------------------------
# Each of these comes from a different recipe, and nothing but this notices
# when one is missing.
log 'Graphics stack'
for essential in usr/lib/libwlroots-0.19.so \
                 usr/lib/libEGL.so.1 \
                 usr/lib/libGLESv2.so.2 \
                 usr/lib/libgbm.so.1 \
                 usr/lib/gbm/dri_gbm.so \
                 usr/lib/libwayland-client.so.0 \
                 usr/lib/libwayland-cursor.so.0 \
                 usr/lib/libxkbcommon.so.0 \
                 usr/bin/seatd \
                 usr/lib/jinx/jinx-as-caller \
                 usr/lib/systemd/system/jinx-session@.service \
                 usr/bin/jinx-compositor \
                 usr/lib/systemd/system/jinx-compositor@.service \
                 usr/bin/jinx-wl-demo \
                 usr/bin/open \
                 usr/lib/jinx/jinx-open-dialog \
                 usr/bin/jinx-bundle \
                 usr/share/jinx/pki/roots/jinx.pem \
                 usr/lib/systemd/system/jinx-open.socket \
                 usr/lib/systemd/system/jinx-crash-reports.service \
                 usr/bin/jinx-picker \
                 usr/lib/systemd/system/jinx-picker.socket \
                 usr/bin/cupsd \
                 usr/bin/jinx-printing \
                 usr/lib/jinx/jinx-print-panel \
                 usr/lib/jinx/jinx-print-pages \
                 usr/lib/systemd/system/jinx-print-panel.socket \
                 usr/lib/jinx/applications/Hello.app/Contents/Bin/hello \
                 usr/lib/jinx/applications/Calculator.app/Contents/Bin/calculator \
                 usr/lib/jinx/applications/Chess.app/Contents/Bin/chess \
                 usr/lib/jinx/applications/Meters.app/Contents/Bin/meters \
                 usr/lib/jinx/applications/Files.app/Contents/Bin/files \
                 "usr/lib/jinx/applications/Activity Monitor.app/Contents/Bin/activity-monitor" \
                 usr/lib/jinx/applications/Console.app/Contents/Bin/console \
                 usr/lib/jinx/applications/Scanner.app/Contents/Bin/scanner \
                 usr/lib/jinx/applications/Terminal.app/Contents/Bin/terminal \
                 "usr/lib/jinx/applications/System Settings.app/Contents/Bin/system-settings" \
                 "usr/lib/jinx/applications/Text Edit.app/Contents/Bin/text-edit" \
                 usr/bin/jinx-splash \
                 usr/lib/systemd/system/jinx-splash.service \
                 usr/bin/jinx-shell \
                 usr/lib/systemd/system/jinx-power@.socket \
                 usr/lib/systemd/system/jinx-power@.service \
                 usr/lib/systemd/system/jinx-shell@.service \
                 usr/share/jinx/wallpapers/harbor.svg \
                 usr/lib/systemd/system/seatd.service; do
    [ -e "$ROOTFS/$essential" ] && pass "$essential" || fail "$essential is missing"
done

# `open` starts nothing else: an application that is not signed by whom the image
# trusts is an icon that does nothing.
for application in "$ROOTFS"/usr/lib/jinx/applications/*.app; do
    if said="$("$QEMU" -L "$ROOTFS" "$ROOTFS/usr/bin/jinx-bundle" verify --system --pki "$ROOTFS/usr/share/jinx/pki" "$application" 2>&1)"; then
        pass "signed: ${said##*/}"
    else
        fail "$said"
    fi
done
keys="$(grep -rlE --include='*.key' --include='*.pem' 'BEGIN [A-Z ]*PRIVATE KEY' "$ROOTFS/usr" "$ROOTFS/etc" 2>/dev/null || true)"
if [ -z "$keys" ]; then pass 'no private key is in the image'; else fail "private keys are in the image: $keys"; fi

# libxkbcommon has the config root compiled in; if the database is not at that
# path, every key produces a keycode and no keysym.
#
# Both halves, and separately, because /usr/share/X11/xkb is a symlink with an
# absolute target — following it from here would resolve against the build
# container's root, where it is not.
if [ -e "$ROOTFS/usr/share/xkeyboard-config-2/symbols/us" ]; then
    pass 'the XKB keymap database is installed'
else
    fail 'the XKB symbols are missing — no key would produce a character'
fi
if [ "$(readlink "$ROOTFS/usr/share/X11/xkb" 2>/dev/null)" = '/usr/share/xkeyboard-config-2' ]; then
    pass '/usr/share/X11/xkb points at it'
else
    fail '/usr/share/X11/xkb does not point at the keymap database libxkbcommon was built for'
fi

# The compositor runs as `jinx`, and its only privilege is membership of the
# group seatd hands devices to. Without the group it starts and finds no seat.
if awk -F: '$1 == "_seatd"' "$ROOTFS/etc/group" 2>/dev/null | grep -q 'jinx'; then
    pass 'the jinx user is in _seatd'
else
    fail 'the jinx user is not in the _seatd group — the compositor would get no devices'
fi

# The file that lets a login shell find the compositor's session. Without it
# an application started from a shell has no display to draw on, which is a
# failure a long way from its cause.
if [ -e "$ROOTFS/etc/profile.d/jinx-session.sh" ]; then
    pass 'a login shell is given the graphical session'
else
    fail 'no /etc/profile.d/jinx-session.sh — an application started from a shell would find no display'
fi

# --- Vulkan, on a machine with no GPU --------------------------------------
# The chain a Vulkan application walks on its first frame, in order, because a
# break anywhere in it looks identical from the application's side: "no Vulkan
# device". Each link is produced by a different recipe.
log 'Vulkan runtime'

[ -e "$ROOTFS/usr/lib/libvulkan.so.1" ] && pass 'the Vulkan loader is installed' \
    || fail 'usr/lib/libvulkan.so.1 is missing'

if [[ " ${JINX_WITH:-} " == *' jinx-vk-probe '* ]]; then
    for essential in usr/bin/jinx-vk-probe \
                     usr/lib/systemd/system/jinx-vk-probe.service; do
        [ -e "$ROOTFS/$essential" ] && pass "$essential" || fail "$essential is missing"
    done

    # The manifest is how the loader finds a driver at all: with no file here the
    # loader initializes, reports zero physical devices, and nothing says why.
    icd="$(find "$ROOTFS/usr/share/vulkan/icd.d" -name '*.json' 2>/dev/null | head -1 || true)"
    if [ -n "$icd" ]; then
        pass "an ICD manifest is installed (${icd##*/})"

        # And the manifest has to name a library that is actually here. It carries
        # an absolute path, which resolves against the build container from this
        # side, so it is read and re-rooted rather than followed.
        named="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["ICD"]["library_path"])' "$icd")"
        case "$named" in
            /*) named="$ROOTFS$named" ;;
            *)  named="$(dirname "$icd")/$named" ;;
        esac
        [ -e "$named" ] && pass "it names ${named#"$ROOTFS"}, which exists" \
            || fail "the ICD manifest names ${named#"$ROOTFS"}, which was not installed"
    else
        fail 'no Vulkan ICD manifest — the loader would find no driver and every application would fail to start'
    fi

    # lavapipe rasterizes by compiling shaders, so LLVM is a runtime dependency of
    # the graphics stack here rather than a build-time one. See
    # base/recipes/llvm-target/recipe.sh.
    # Captured rather than piped into `grep -q`: this script runs under pipefail,
    # grep exits on the first match, and whether find is still writing when that
    # happens is a race — so the piped form passes or fails by timing.
    llvm_libraries="$(find "$ROOTFS/usr/lib" -maxdepth 1 -name 'libLLVM.so.*' 2>/dev/null || true)"
    if [ -n "$llvm_libraries" ]; then
        pass 'libLLVM is present for lavapipe to JIT with'
    else
        fail 'no libLLVM — the software rasterizer has no back end'
    fi
else
    # A large library that nothing in a default image can use.
    if find "$ROOTFS/usr/lib" -maxdepth 1 -name 'libLLVM.so.*' | grep -c . >/dev/null; then
        fail 'libLLVM is in the image, which was not asked for'
    else
        pass 'no software Vulkan driver, as asked'
    fi
fi

# --- What is promised of the running system -------------------------------
# Whether it is kept takes a boot; whether each check is written right does not.
log 'Promises'
if out="$("$QEMU" -L "$ROOTFS" "$ROOTFS/usr/bin/jinx-conformance" --list \
          "$ROOTFS/usr/lib/jinx/conformance" 2>&1)"; then
    pass "$(printf '%s\n' "$out" | wc -l) checks for jinx-conformance"
else
    fail "jinx-conformance cannot read its checks: $out"
fi

# --- A font ---------------------------------------------------------------
# Anbu parses TrueType itself and searches /usr/share/fonts; with nothing
# there the interface lays out correctly and draws no text at all.
for font in inter/Inter-Regular jetbrains-mono/JetBrainsMonoNL-Regular dejavu/DejaVuSans noto/NotoSansArabic-Regular noto/NotoColorEmoji; do
    if [ -e "$ROOTFS/usr/share/fonts/truetype/$font.ttf" ]; then
        pass "${font##*/}.ttf is installed"
    else
        fail "no font at /usr/share/fonts/truetype/$font.ttf, where Platform looks for it"
    fi
done

echo
[ "$failures" -eq 0 ] || die "$failures rootfs check(s) failed for $JINX_ARCH"
log "Base rootfs sanity passed for $JINX_ARCH ($(du -sh "$ROOTFS" | cut -f1))"
