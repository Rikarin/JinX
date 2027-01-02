#!/usr/bin/env bash
# run-qemu <arm64|x86_64> [--vnc] [--check | --login-check | --data-check | --graphics-check [seconds]] [qemu args...]
#
# Boots a JinX disk image. Runs inside the vm container (docker/vm.Dockerfile),
# with the image directory bind-mounted at /images.
#
# Five modes:
#   interactive       serial console on stdio — this is `run-vm.sh --arch arm64`
#
# --vnc adds a VNC server on 5900 to any of them, which is the only way to see
# what is drawn: the guest's display device exists in every mode and nothing is
# attached to it otherwise.
#   --check           boot unattended and assert that a login prompt appeared.
#   --login-check     everything --check does, then log in twice: as root, to
#                     see that no unit failed and that jinx-conformance finds
#                     every promise kept, and as the user, to see that they land
#                     in a working zsh.
#   --data-check      read the /data layout back off a running system —
#                     filesystem type, subvolumes, mount options,
#                     symlinks — and then take a snapshot,
#                     delete the file it captured, and read the file back out
#                     of the snapshot. trinix2 docs/plan/10 § Rewind as a test.
#   --graphics-check  run a Wayland client under the compositor, look at the
#                     screen while its window is open, and kill it.

set -euo pipefail

arch="${1:?usage: run-qemu <arm64|x86_64> [--vnc] [--disk virtio|nvme|usb] [--check|--login-check|--data-check|--graphics-check [seconds]] [qemu args...]}"
shift

check=0
login_check=0
data_check=0
graphics_check=0
timeout_s=0
vnc=0

# --vnc before the mode, because it applies to the interactive one and the mode
# words are all that follow it.
if [ "${1:-}" = '--vnc' ]; then
    vnc=1
    shift
fi

# How the disk is attached: virtio as in a virtual machine, or as in a real one.
disk=virtio
if [ "${1:-}" = '--disk' ]; then
    disk="${2:-}"
    shift 2
fi
case "$disk" in
    virtio) disk_device=(-device virtio-blk-pci,drive=jinx-root,bootindex=0) ;;
    nvme)   disk_device=(-device nvme,drive=jinx-root,serial=jinx,bootindex=0) ;;
    usb)    disk_device=(-device qemu-xhci,id=stick -device usb-storage,bus=stick.0,drive=jinx-root,removable=on,bootindex=0) ;;
    *)      echo "run-qemu: a disk is virtio, nvme or usb, and not '$disk'" >&2; exit 1 ;;
esac

case "${1:-}" in
    --check)          check=1; shift ;;
    --login-check)    check=1; login_check=1; shift ;;
    --data-check)     check=1; data_check=1; shift ;;
    --graphics-check) check=1; graphics_check=1; shift ;;
esac
if [ "$check" -eq 1 ]; then
    case "${1:-}" in
        ''|-*) ;;
        *) timeout_s="$1"; shift ;;
    esac
fi

# The account the login check drives. Matches the jinx-system recipe, which
# is where these are actually decided.
JINX_LOGIN_USER="${JINX_LOGIN_USER:-jinx}"
JINX_LOGIN_PASSWORD="${JINX_LOGIN_PASSWORD:-jinx}"

images="${JINX_IMAGES:-/images}"
image="$images/jinx-$arch.img"
[ -f "$image" ] || { echo "run-qemu: no image at $image" >&2; exit 1; }

# The firmware's variable store has to be writable, and the image ships
# read-only — so every boot starts from a fresh copy. That also means no boot
# entry survives a reboot, which is why the ESP carries the removable-media
# fallback path (see image/scripts/build-image.sh).
vars="$(mktemp -d)/vars.fd"

die() { echo "run-qemu: $*" >&2; exit 1; }

# Firmware paths move between Debian releases (OVMF_CODE.fd became
# OVMF_CODE_4M.fd, AAVMF lives in two places), so each is looked up rather than
# hardcoded — and a miss is reported as a missing package, not as an empty
# variable that QEMU turns into something less obvious three lines later.
first_existing() {
    local candidate
    for candidate in "$@"; do
        [ -f "$candidate" ] && { printf '%s' "$candidate"; return 0; }
    done
    return 1
}

case "$arch" in
    arm64)
        qemu=qemu-system-aarch64
        code="$(first_existing /usr/share/AAVMF/AAVMF_CODE.fd /usr/share/qemu-efi-aarch64/QEMU_EFI.fd)" \
            || die 'no arm64 UEFI firmware found — is qemu-efi-aarch64 installed?'
        vars_template="$(first_existing /usr/share/AAVMF/AAVMF_VARS.fd)" \
            || die 'no arm64 UEFI variable store found — is qemu-efi-aarch64 installed?'
        # cortex-a76, not the more usual a72: JinX's userland is compiled
        # with -march=armv8.2-a and the a72 is an 8.0 core, so half the base
        # system would take an illegal instruction on the first boot.
        machine=(-machine virt -cpu cortex-a76)
        # arm64's virt machine has no built-in display adapter, so there is
        # nothing to suppress.
        extra_display=()
        # Enough for the whole sequence, not just the boot: reaching a login
        # prompt is well under a minute, but --login-check then logs in
        # twice, all under emulation.
        default_timeout=900
        ;;
    x86_64)
        qemu=qemu-system-x86_64
        code="$(first_existing /usr/share/OVMF/OVMF_CODE_4M.fd /usr/share/OVMF/OVMF_CODE.fd /usr/share/ovmf/OVMF.fd)"
        vars_template="$(first_existing /usr/share/OVMF/OVMF_VARS_4M.fd /usr/share/OVMF/OVMF_VARS.fd)"
        # -cpu max for the same reason: -march=x86-64-v2 needs SSE4.2, and
        # QEMU's default qemu64 model does not have it.
        machine=(-machine q35 -cpu max)
        extra_display=(-vga none)
        # Roughly double arm64's: emulating a different instruction set costs
        # more than emulating the host's own.
        default_timeout=1800
        ;;
    *)
        echo "run-qemu: unknown architecture '$arch'" >&2; exit 1 ;;
esac

cp "$vars_template" "$vars"

# The processor itself runs x86_64, where it is lent to the container
# (scripts/run-vm.sh): many times as fast, and as on a real machine. Emulated, one
# start in three had a byte of a file's page in memory turn to zero, and a program
# end by it (#152). arm64's processor above is one that only an emulator has.
accel=()
if [ "$arch" = x86_64 ] && [ "$(uname -m)" = x86_64 ] && [ -w /dev/kvm ]; then
    accel=(-accel kvm)
    echo '==> with KVM'
fi

args=(
    "${machine[@]}"
    ${accel[@]+"${accel[@]}"}
    -smp 4
    -m 2048
    -drive "if=pflash,format=raw,unit=0,readonly=on,file=$code"
    -drive "if=pflash,format=raw,unit=1,file=$vars"
    # snapshot=on: writes go to a temporary overlay and are discarded on exit.
    # The guest's root is read-only, but /data is not, and journald starts
    # writing to it within seconds of boot — so without this every boot would
    # modify the artifact and invalidate the digest next to it. Phase 7 will
    # want a persistent mode to exercise A/B updates; it does not exist yet
    # because nothing has needed it.
    -drive "if=none,id=jinx-root,format=raw,snapshot=on,file=$image"
    "${disk_device[@]}"
    -device virtio-rng-pci
    -netdev user,id=net0
    -device virtio-net-pci,netdev=net0
    # A display device, even though nothing here looks at it. virtio-gpu is
    # what gives the guest a DRM device to modeset, and the compositor has
    # nothing to run on without one. No virgl: that would need the *host* to
    # have a GL context, and the host is a container built on the promise that
    # the Mac needs nothing installed — so the guest gets a KMS device with
    # dumb buffers and the compositor draws with the processor.
    -device virtio-gpu-pci,id=screen
    # A keyboard and a pointer, so libinput has something to enumerate. Without
    # them the only input device in the machine is the ACPI power button, and
    # the compositor's entire input path goes untested.
    -device virtio-keyboard-pci
    #
    # The tablet belongs to the display and the touch screen does not, so that a
    # button sent to the display is the tablet's: both have buttons.
    -device virtio-tablet-pci,display=screen
    -device virtio-multitouch-pci
    # A sound card, which plays to nobody and records silence.
    -audiodev none,id=sound
    -device virtio-sound-pci,audiodev=sound
    # -vga none stops x86_64's q35 adding a second, emulated adapter that the
    # guest would have to choose between. What happens to the picture is
    # decided below.
    "${extra_display[@]}"
)

# ---------------------------------------------------------------------------
# Where the picture goes.
# ---------------------------------------------------------------------------
#
# Headless by default, and not only because of the checks: QEMU runs in a
# container, and a container has no display to open a window on. The guest still
# has a virtio-gpu to modeset — the compositor needs one to run at all — and
# ordinarily nothing looks at what it draws.
#
# --vnc is how to look. QEMU serves the same framebuffer over VNC, the container
# publishes the port, and macOS has a VNC client built in — so seeing the
# desktop still needs nothing installed on the Mac, which is the promise the
# whole VM tier is built on. Bound to 0.0.0.0 rather than localhost because
# "localhost" inside a container is the container.
if [ "$vnc" -eq 1 ]; then
    # ⚠ With a password, and not for security — this is loopback-only and the
    # image's own accounts are published in the README. It is because a QEMU
    # with no password offers exactly one security type, "None", and macOS's
    # built-in Screen Sharing refuses to speak to a server that offers only
    # that. A password makes QEMU offer VNC authentication as well, which is
    # what Apple's client is looking for.
    #
    # `jinx`, for the same reason the accounts use it: a development image
    # with a known credential is one somebody can actually get into.
    args+=(
        -object "secret,id=vncpassword,data=${JINX_VNC_PASSWORD:-jinx}"
        -display vnc=0.0.0.0:0,password-secret=vncpassword
    )
    echo '==> VNC on port 5900 — open vnc://localhost:5900 — password: jinx'
else
    args+=(-display none)
fi

if [ "$check" -eq 1 ]; then
    [ "$timeout_s" -gt 0 ] || timeout_s="$default_timeout"
    serial_log="$images/serial-$arch.log"

    # One check per architecture at a time.
    #
    # Every unattended run drives the same image and writes the same console
    # log, and two of them at once interleave into that one file — so each
    # reads the other's output and both verdicts become fiction. That is not
    # hypothetical: it produced a PASS for a compositor that was in a restart
    # loop, and then a FAIL for one that was working, and cost more time than
    # every real bug in this file put together.
    #
    # A verdict that can be wrong in both directions is worse than no verdict,
    # so this refuses to run rather than queueing: a check that silently waited
    # would just hide the mistake of starting two.
    exec 9>"$images/.check-$arch.lock"
    if ! flock --nonblock 9; then
        echo "run-qemu: another $arch check is already running (see $serial_log)" >&2
        exit 1
    fi

    qemu_log="$images/qemu-$arch.log"

    echo "==> booting jinx-$arch.img unattended (up to ${timeout_s}s); console -> ${serial_log}"

    : > "$serial_log"

    # A fifo for the console's input side. --check never writes to it, but
    # --login-check has to type, and QEMU wants a real file descriptor rather
    # than something appearing on stdin later.
    console_in="$(mktemp -d)/console.in"
    mkfifo "$console_in"

    # QEMU's monitor, for a picture of the screen. What it says is not read.
    monitor="$(mktemp -d)/monitor"
    mkfifo "$monitor.in" "$monitor.out"
    exec 5<>"$monitor.in" 6<>"$monitor.out"

    # And one that takes JSON, which has a way to say where a finger is.
    mkfifo "$monitor-json.in" "$monitor-json.out"
    exec 7<>"$monitor-json.in" 8<>"$monitor-json.out"
    printf '{"execute":"qmp_capabilities"}\n' >&7

    # QEMU's own diagnostics go to a separate file rather than /dev/null: a
    # missing firmware blob or an unsupported machine type produces no serial
    # output at all, and "the console log is empty" is a much worse error
    # message than the one QEMU already wrote.
    "$qemu" "${args[@]}" -serial stdio \
        -chardev "pipe,id=monitor,path=$monitor" -mon chardev=monitor \
        -chardev "pipe,id=json,path=$monitor-json" -mon chardev=json,mode=control < "$console_in" > "$serial_log" 2>"$qemu_log" &
    qemu_pid=$!

    # Held open for the life of the run: closing it would send EOF to the
    # guest's console, which agetty reads as the session ending.
    exec 3>"$console_in"

    # Watch the console rather than waiting out the clock. Nothing tells QEMU
    # that the boot succeeded, so a plain `timeout` would make every passing
    # run take as long as a failing one — which is the difference between a
    # check that gets run and one that gets skipped.
    #
    # agetty writes /etc/issue and then "<hostname> login:" with no newline
    # after it, so the prompt is the last thing in the log rather than a line
    # of its own — hence a plain substring match.
    deadline=$((SECONDS + timeout_s))

    # await <pattern> — wait for something to appear on the console.
    #
    # The console is a log file being appended to, so this greps it rather than
    # reading a stream: a prompt written without a trailing newline never
    # arrives as a "line", and half of what this waits for is a prompt.
    # An optional second argument bounds one wait, so a single failed
    # assertion cannot spend the entire run's budget waiting for a line that is
    # never coming. The overall deadline still wins.
    await() { await_count "$1" 1 "${2:-0}"; }

    # await_count <pattern> <occurrences> [seconds]
    #
    # The count exists because this check logs in twice, and "wait for a login
    # prompt" means the *second* one the second time. Matching on a whole file
    # that already contains the first would otherwise return immediately.
    await_count() {
        local pattern="$1" want="$2" limit="${3:-0}" until_t="$deadline"
        if [ "$limit" -gt 0 ] && [ $((SECONDS + limit)) -lt "$deadline" ]; then
            until_t=$((SECONDS + limit))
        fi

        while kill -0 "$qemu_pid" 2>/dev/null; do
            # `grep -c` prints its count *and* exits non-zero when the count is
            # zero, so `|| echo 0` used to append a second line and `[` then
            # complained about "0\n0" on every poll until the pattern matched.
            # The count is captured and defaulted instead.
            local seen
            seen="$(grep -ac "$pattern" "$serial_log" 2>/dev/null || true)"
            [ "${seen:-0}" -ge "$want" ] && return 0
            [ "$SECONDS" -ge "$until_t" ] && return 1
            sleep 2
        done
        return 1
    }

    # type <text> — send a line to the guest's console.
    #
    # \r, not \n: this is a terminal line discipline, and it expects the
    # carriage return a real terminal sends.
    type_line() { printf '%s\r' "$1" >&3; sleep 1; }

    # As zsh ends its own, and bash does not: a percent sign, and then it takes what
    # is pasted in one piece.
    zsh_prompt='% .*\[?2004h'

    # pixel <file> <x> <y> — of a PPM as QEMU writes them, as six hex digits.
    pixel() {
        local magic width height rest header
        [ -s "$1" ] || { echo none; return 0; }
        { read -r magic; read -r width height; read -r rest; } < "$1"
        header=$((${#magic} + ${#width} + ${#height} + ${#rest} + 4))
        od -An -tx1 -j $((header + ($3 * width + $2) * 3)) -N 3 "$1" | tr -d ' \n'
    }

    # What a hand does, at pixels of a screen of $screen_width by $screen_height.
    # QEMU counts 32768 to a side.
    input() { printf '{"execute":"input-send-event","arguments":{%s"events":[%s]}}\n' "$1" "$2" >&7; sleep 1; }
    across() { echo $((($1 * 32768 + 16384) / screen_width)); }
    down() { echo $((($1 * 32768 + 16384) / screen_height)); }
    point_at() {
        input '"device":"screen",' "$(printf '{"type":"abs","data":{"axis":"x","value":%d}},{"type":"abs","data":{"axis":"y","value":%d}}' \
            "$(across "$1")" "$(down "$2")")"
    }
    # Let go of at once in a click: who holds an icon of the dock gets its menu.
    left_button() { input '"device":"screen",' '{"type":"btn","data":{"button":"left","down":'"$1"'}}'; }
    click_at() {
        point_at "$1" "$2"
        printf '{"execute":"input-send-event","arguments":{"device":"screen","events":[{"type":"btn","data":{"button":"left","down":%s}}]}}\n' true >&7
        sleep 0.1
        left_button false
    }
    touch_at() {
        local finger='"slot":0,"tracking-id":1'
        input '' "$(printf '{"type":"mtt","data":{"type":"begin",%s,"axis":"x","value":0}},{"type":"mtt","data":{"type":"data",%s,"axis":"x","value":%d}},{"type":"mtt","data":{"type":"data",%s,"axis":"y","value":%d}},{"type":"btn","data":{"button":"touch","down":true}}' \
            "$finger" "$finger" "$(across "$1")" "$finger" "$(down "$2")")"
        input '' '{"type":"mtt","data":{"type":"end","slot":0,"tracking-id":-1,"axis":"x","value":0}},{"type":"btn","data":{"button":"touch","down":false}}'
    }

    reached=0
    verdict=''

    if await 'login:'; then
        reached=1
    fi

    if [ "$reached" -eq 1 ] && [ "$data_check" -eq 1 ]; then
        # trinix2 docs/plan/10 § Rewind, read back off a running kernel rather than off
        # the image. image-sanity.sh already asserts the subvolumes exist in the
        # root tree of the partition; what it cannot say is whether /etc/fstab
        # mounted them, whether the kernel accepted the mount options, or
        # whether a snapshot can actually be taken and read. That last one is
        # the whole point of the change and nothing had ever done it.
        #
        # ⚠ Two constraints shape every line typed below.
        #
        # There is no grep, sed or awk in the base image — the Phase 2 set is
        # coreutils, bash and util-linux — so nothing filters in the guest
        # beyond bash's own `case`. The guest prints facts; the assertions are
        # made here, on the host, against the console log.
        #
        # And a serial console echoes what is typed at it, so `await` matching
        # a marker that appears in the command would pass without the guest
        # doing anything at all. Two ways out are used. Where the fact is
        # already a string the command does not contain — a mount option, a
        # subvolume path, a stat result — it is asserted directly. Where a
        # boolean is wanted, the marker is assembled from a variable — the
        # guest runs `w=REWIND; echo "${w}-PROBE-CONTENT"`, so the literal
        # REWIND-PROBE-CONTENT only ever exists in the output.
        echo '==> logging in as root to read back the /data layout'
        type_line 'root'

        if await 'Password' 120; then
            type_line "${JINX_ROOT_PASSWORD:-jinx}"

            if await 'root@jinx' 240; then
                # --- Is it Btrfs, and did the options take? -----------------
                # /proc/self/mounts is the kernel's own account of what it
                # mounted and with what, which is a stronger statement than
                # /etc/fstab's intent — an option the kernel did not understand
                # would have failed the mount, and one it silently dropped
                # would be missing here.
                # Single-quoted deliberately: $m and friends are the guest
                # shell's variables, and expanding them here would send the
                # host's empty ones down the wire instead.
                # shellcheck disable=SC2016
                type_line 'while read -r d m t o r; do case "$m" in /data|/data/*) echo "MNT $m $t $o";; esac; done < /proc/self/mounts'

                if ! await '/data btrfs rw,noatime' 60; then
                    verdict="$verdict data-is-btrfs-noatime"
                fi
                if ! await 'compress=zstd:1' 30; then
                    verdict="$verdict compression"
                fi
                if ! await 'discard=async' 30; then
                    verdict="$verdict discard"
                fi

                # Each subvolume at the mount point image/README.md says it
                # belongs at. The subvol= option is what distinguishes them, so
                # matching on it is matching on the thing that could be wrong.
                local_missing=''
                for sv in '/@home' '/@apps' '/@var'; do
                    await "subvol=$sv" 30 || local_missing="$local_missing $sv"
                done
                [ -z "$local_missing" ] || verdict="$verdict subvol-mounts($local_missing )"

                # --- Do the subvolumes exist, .snapshots included? ----------
                # .snapshots is never mounted — it is reached through the top
                # level, which is why /data is mounted subvolid=5 — so the
                # mount check above cannot see it and this is the only place it
                # is observed on a running system.
                type_line 'btrfs subvolume list /data'
                for sv in '@home' '@apps' '@var' '.snapshots'; do
                    await "path $sv" 30 || verdict="$verdict subvolume($sv)"
                done

                # --- Do the symlinks land in the right subvolume? -----------
                # `stat -c %m` prints the mount point a path resolves onto,
                # which is exactly the question: /var is a symlink into /data,
                # and what matters is not that it resolves but that it resolves
                # into @var rather than into the top level.
                # ⚠ -L is not optional. GNU stat does not dereference by
                # default, so without it /Applications, a symlink in its
                # final component, would report the mount point the *link* sits on rather than
                # the one it points into, and this check would pass on a system
                # where every symlink was broken.
                type_line "stat -L -c '%m %n' /var/log /Applications /home/$JINX_LOGIN_USER"

                if ! await '/data/var /var/log' 60; then
                    verdict="$verdict var-on-@var"
                fi
                if ! await '/data/Applications /Applications' 30; then
                    verdict="$verdict applications-on-@apps"
                fi
                if ! await "/data/home /home/$JINX_LOGIN_USER" 30; then
                    verdict="$verdict home-on-@home"
                fi

                # --- The snapshot, which is the entire point ----------------
                # Write a file, snapshot the subvolume holding it, delete the
                # file, and read it back out of the snapshot. If this does not
                # work then nothing else in this check matters: the layout
                # would be correct and useless.
                #
                # REWIND-PROBE-CONTENT is assembled from $w so that the literal
                # exists only in the file and in what cat prints — never in the
                # echoed command line. That is what lets the same string be
                # awaited twice, once before the snapshot and once from inside
                # it, with await_count telling the two apart.
                type_line "w=REWIND; echo \"\${w}-PROBE-CONTENT\" > /data/home/$JINX_LOGIN_USER/rewind-probe.txt; cat /data/home/$JINX_LOGIN_USER/rewind-probe.txt"
                if ! await 'REWIND-PROBE-CONTENT' 60; then
                    verdict="$verdict probe-file-write"
                fi

                # -r, a read-only snapshot: that is what a backup is, and it
                # also makes the next assertion possible. The source is named
                # through the top-level mount (/data/@home) rather than through
                # /data/home, because `btrfs subvolume snapshot` wants the
                # subvolume's own root and /data/home is a mount point.
                type_line 'btrfs subvolume snapshot -r /data/@home /data/.snapshots/probe'
                type_line 'btrfs subvolume list /data'
                if ! await 'path .snapshots/probe' 60; then
                    verdict="$verdict snapshot-create"
                fi

                type_line "g=GONE; rm -f /data/home/$JINX_LOGIN_USER/rewind-probe.txt; [ -e /data/home/$JINX_LOGIN_USER/rewind-probe.txt ] || echo \"\${g}-FROM-LIVE\""
                if ! await 'GONE-FROM-LIVE' 60; then
                    verdict="$verdict probe-file-delete"
                fi

                # The second occurrence. The first was the cat above, before
                # the snapshot existed; this one can only have come out of the
                # snapshot, because the live copy no longer exists.
                type_line 'cat /data/.snapshots/probe/'"$JINX_LOGIN_USER"'/rewind-probe.txt'
                if ! await_count 'REWIND-PROBE-CONTENT' 2 60; then
                    verdict="$verdict snapshot-read-back"
                fi

                # A read-only snapshot that accepts writes is not a backup.
                type_line "r=RO; touch /data/.snapshots/probe/$JINX_LOGIN_USER/rewind-probe.txt 2>/dev/null || echo \"\${r}-SNAPSHOT-IS-READONLY\""
                if ! await 'RO-SNAPSHOT-IS-READONLY' 60; then
                    verdict="$verdict snapshot-not-readonly"
                fi

                # And that it can be removed again, which is the half of
                # trinix2 docs/plan/10's retention policy that reclaims space. A
                # snapshot regime that cannot thin itself fills the disk.
                # shellcheck disable=SC2016  # $d is the guest's, as above
                type_line 'd=DEL; btrfs subvolume delete /data/.snapshots/probe > /dev/null 2>&1 && [ ! -d /data/.snapshots/probe ] && echo "${d}-SNAPSHOT-OK"'
                if ! await 'DEL-SNAPSHOT-OK' 60; then
                    verdict="$verdict snapshot-delete"
                fi

                type_line 'exit'
            else
                verdict="$verdict root-shell"
            fi
        else
            verdict="$verdict root-password-prompt"
        fi
    fi

    if [ "$reached" -eq 1 ] && [ "$login_check" -eq 1 ]; then
        # Two logins: root, whose shell is bash, and the user, whose shell is
        # zsh. A console echoes what is typed at it, so each marker is
        # assembled by the guest and never appears in the command itself.
        echo '==> logging in as root to look for failed units'
        type_line 'root'

        if await 'Password' 120; then
            type_line "${JINX_ROOT_PASSWORD:-jinx}"

            # Wait for the prompt before typing at it. Characters sent earlier
            # sit in the tty buffer and arrive doubled.
            if await 'root@jinx' 240; then
                # --wait: the login prompt appears before boot has finished.
                # shellcheck disable=SC2016  # the variables are the guest's
                type_line 'm=SYSTEM; s=$(systemctl is-system-running --wait); echo "$m-STATE-$s"; systemctl --failed --no-pager'
                if ! await 'SYSTEM-STATE-running' 300; then
                    verdict="$verdict system-running"
                fi

                # The time zone can be set, though /etc cannot be written, and
                # programs follow. Nepal's clocks never change.
                # shellcheck disable=SC2016
                type_line 'm=ZONE; timedatectl set-timezone Asia/Kathmandu; echo "$m-IS-$(date +%z)-$(timedatectl show -P Timezone)"; timedatectl set-timezone UTC; echo "$m-THEN-$(date +%z)"'
                await 'ZONE-IS-+0545-Asia/Kathmandu' 60 && await 'ZONE-THEN-+0000' 60 || verdict="$verdict time-zone"

                # What each component promises of a running system. As root
                # nothing is skipped, and a check that is has seen nothing.
                # shellcheck disable=SC2016
                # Some of it is of a desktop, which nobody has logged in to.
                type_line 'm=CONFORMANCE; jinx-login open jinx; jinx-conformance; echo "$m-EXIT-$?"'
                await 'CONFORMANCE-EXIT-0' 180 && await ' passed, 0 failed, 0 skipped' 10 || verdict="$verdict conformance"

                # The login has a session, and adds someone, who logs in later.
                # shellcheck disable=SC2016
                type_line 'm=SESSION; echo "$m-OF-$(loginctl show-session "$XDG_SESSION_ID" -P Service)"'
                await 'SESSION-OF-login' 60 || verdict="$verdict logind-session"
                # shellcheck disable=SC2016
                type_line 'm=ACCOUNT; busctl call io.jinx.Accounts /io/jinx/Accounts io.jinx.Accounts Create ssbs ada "Ada Lovelace" false secret; echo "$m-IS-$(id -un 1001)-$(stat -c %U-%a /home/ada)"'
                await 'ACCOUNT-IS-ada-ada-700' 60 || verdict="$verdict account"

                type_line 'exit'
            else
                verdict="$verdict root-shell"
            fi
        else
            verdict="$verdict root-password-prompt"
        fi

        echo "==> logging in as ${JINX_LOGIN_USER} to check the login shell"
        if await_count 'jinx login:' 2 300; then
            type_line "$JINX_LOGIN_USER"

            if await_count 'Password' 2 120; then
                type_line "$JINX_LOGIN_PASSWORD"

                # zsh names neither the user nor the machine where one is at it.
                if await "$zsh_prompt" 120; then
                    # shellcheck disable=SC2016
                    type_line 'm=LOGIN; echo "$m-SHELL-zsh-$ZSH_VERSION-${options[login]}"'
                    if ! await 'LOGIN-SHELL-zsh-[0-9.]*-on' 60; then
                        verdict="$verdict zsh-login-shell"
                    fi

                    # Completion is loadable modules and functions from
                    # /usr/share/zsh: the part of a cross-built zsh that breaks.
                    # shellcheck disable=SC2016
                    type_line 'm=ZSH; zmodload zsh/complist && (( $+functions[compdef] && $+_comps[jinx-settings] )) && echo "$m-COMPLETION-OK"'
                    if ! await 'ZSH-COMPLETION-OK' 60; then
                        verdict="$verdict zsh-completion"
                    fi

                    # A file is found as it is saved, by its name and then by
                    # what is in it.
                    # shellcheck disable=SC2016
                    type_line 'm=FOUND; mkdir -p ~/Documents; echo "a quokka" > ~/Documents/sighting.txt; until jinx-beacon find sighting; do sleep 0.2; done; echo "$m-BY-NAME"; until jinx-beacon find quokka; do sleep 0.2; done; echo "$m-BY-CONTENT"'
                    await 'FOUND-BY-NAME' 60 && await 'FOUND-BY-CONTENT' 60 || verdict="$verdict search"

                    # An administrator, but not the system.
                    # shellcheck disable=SC2016
                    type_line 'm=EVE; busctl call io.jinx.Accounts /io/jinx/Accounts io.jinx.Accounts Create ssbs eve Eve true x; id eve >/dev/null 2>&1 || echo "$m-REFUSED"'
                    await 'EVE-REFUSED' 60 || verdict="$verdict account-refused"

                    # And is one once they say so. A wrong password is not that.
                    # shellcheck disable=SC2016
                    type_line 'm=SUDO; echo "$m-IS-$(sudo id -u)"; exit'
                    if await 'Password for jinx' 60; then
                        type_line 'wrong'
                        await 'Sorry, try again' 60 || verdict="$verdict sudo-wrong-password"
                        type_line "$JINX_LOGIN_PASSWORD"
                        await 'SUDO-IS-0' 60 || verdict="$verdict sudo"
                    else
                        verdict="$verdict sudo-prompt"
                    fi

                    echo '==> logging in as who was just added'
                    if await_count 'jinx login:' 3 300 && type_line 'ada' && await_count 'Password:' 3 120 && prompts="$(grep -ac "$zsh_prompt" "$serial_log")" && type_line 'secret' && await_count "$zsh_prompt" $((prompts + 1)) 120; then
                        # shellcheck disable=SC2016
                        type_line 'm=ADA; echo "$m-HAS-$(id -u)-$XDG_RUNTIME_DIR-$(systemctl --user is-active default.target)"'
                        await 'ADA-HAS-1001-/run/user/1001-active' 60 || verdict="$verdict account-session"
                    else
                        verdict="$verdict account-login"
                    fi
                else
                    verdict="$verdict user-prompt"
                fi
            else
                verdict="$verdict password-prompt"
            fi
        else
            verdict="$verdict second-login-prompt"
        fi
    fi

    if [ "$reached" -eq 1 ] && [ "$graphics_check" -eq 1 ]; then
        # The demo prints what happened to it, and its unit sends that to the
        # console. A marker of ours is assembled by the guest, so that the
        # command as the console echoes it never matches.
        echo '==> logging in as root to look at the compositor'
        type_line 'root'

        if await 'Password' 120 && type_line "${JINX_ROOT_PASSWORD:-jinx}" && await 'root@jinx' 240; then
            # The login window comes first, and nobody's desktop is there.
            # shellcheck disable=SC2016  # the variables are the guest's
            type_line 'm=WINDOW; until [[ $(journalctl -u jinx-shell@34 -o cat --no-pager) == *"wallpaper"*" on "* ]]; do sleep 1; done; echo "$m-$(systemctl is-active jinx-compositor@34)-$(systemctl is-active jinx-compositor@1000)"'
            await 'WINDOW-active-inactive' 300 || verdict="$verdict login-window"
            # Who is logged in by root's word. And the screen is not dimmed meanwhile: a
            # check on an emulated machine takes its time, and touches nothing.
            # shellcheck disable=SC2016
            type_line 'm=OPENED; jinx-login open jinx; echo "$m-$?-$(systemctl is-active jinx-compositor@34)"; systemd-run --uid=jinx --wait -q -E XDG_RUNTIME_DIR=/run/user/1000 jinx-settings write io.jinx.Shell lock.dims-after 0; systemd-run --uid=jinx --wait -q -E XDG_RUNTIME_DIR=/run/user/1000 jinx-settings write io.jinx.Shell lock.locks-after 0'
            await 'OPENED-0-inactive' 180 || verdict="$verdict login-open"
            # shellcheck disable=SC2016  # the variables are the guest's
            type_line 'm=COMPOSITOR; s=$(systemctl is-system-running --wait); echo "$m-SYSTEM-$s"; echo "$m-IS-$(systemctl is-active jinx-compositor@1000)"; journalctl -u jinx-compositor@1000 -o cat --no-pager'
            await 'COMPOSITOR-SYSTEM-running' 300 || verdict="$verdict system-running"
            await 'COMPOSITOR-IS-active' 60       || verdict="$verdict compositor-started"
            # A cable gave an address with nothing set up, and others are kept out.
            # shellcheck disable=SC2016
            type_line 'm=CABLE; until [[ "$(jinx-network list)" == *wired*online*10.0.2.* ]]; do sleep 0.5; done; echo "$m-ONLINE"'
            await 'CABLE-ONLINE' 120 || verdict="$verdict wired-network"
            # shellcheck disable=SC2016
            type_line 'm=FIREWALL; [[ "$(nft list table inet jinx_firewall)" == *"hook input"*"policy drop"* ]] && echo "$m-KEEPS-OTHERS-OUT"'
            await 'FIREWALL-KEEPS-OTHERS-OUT' 60 || verdict="$verdict firewall"
            # A radio that is made up: what Wi-Fi needs of the kernel and iwd is there.
            # shellcheck disable=SC2016
            type_line 'm=RADIO; modprobe mac80211_hwsim radios=1; jinx-network wifi on; until [[ "$(jinx-network list)" == *wlan*wifi* ]]; do sleep 0.5; done; echo "$m-THERE"'
            await 'RADIO-THERE' 120 || verdict="$verdict wifi"
            # And one for Bluetooth, which systemd starts both services for.
            # shellcheck disable=SC2016
            type_line 'm=BLUETOOTH; modprobe -a hci_vhci uhid; exec 9<> /dev/vhci; until [[ "$(jinx-bluetooth list)" == bluetooth*o[nf]* ]]; do sleep 0.5; done; exec 9>&-; echo "$m-THERE"'
            await 'BLUETOOTH-THERE' 120 || verdict="$verdict bluetooth"
            # There is a sound card, and the user is told of it.
            # shellcheck disable=SC2016
            type_line 'm=SOUND; until [[ "$(systemd-run --uid=jinx --pipe --wait -q -E XDG_RUNTIME_DIR=/run/user/1000 jinx-sound list)" == *output*used* ]]; do sleep 0.5; done; echo "$m-HAS-A-CARD"'
            await 'SOUND-HAS-A-CARD' 120 || verdict="$verdict sound"
            await 'output [^ ]* [0-9]*x[0-9]*' 60 || verdict="$verdict output"
            # There is no GPU, which it has to find out by itself.
            await 'drawn by the processor' 60 || verdict="$verdict renderer"
            # What it would draw with one, by a program that stands in for it.
            # shellcheck disable=SC2016
            type_line 'm=COMPARED; jinx-compositor --compare && echo "$m-SAME" || echo "$m-NOT"'
            await 'COMPARED-[SN]' 300 || true
            await 'COMPARED-SAME' 5 || verdict="$verdict gpu-picture"
            # shellcheck disable=SC2016
            type_line 'drew() { [[ $(journalctl _PID=$(systemctl show -P MainPID jinx-shell@1000) -o cat --no-pager) == *wallpaper*" on "* ]]; }; m=SHELL; until drew; do sleep 1; done; echo "$m-DREW"'
            await 'SHELL-DREW' 180 || verdict="$verdict wallpaper"

            # It stays when its user logs out somewhere else.
            # shellcheck disable=SC2016
            type_line 'm=STAYS; echo "$m-$(loginctl show-user -P Linger jinx)"'
            await 'STAYS-yes' 60 || verdict="$verdict stays-after-logout"

            type_line 'systemctl start jinx-wl-demo'
            await 'JINX-WL-DEMO: jinx globals shell=1 menu=1' 120 || verdict="$verdict jinx-protocols"
            # What is drawn around a window, and behind it.
            await 'capabilities shadow=1 blur=1' 60 || verdict="$verdict shell-capabilities"
            await 'shadow margins 18,12,18,24' 60 || verdict="$verdict shadow-margins"
            await 'menu exported' 60              || verdict="$verdict menu"
            await 'JINX-WL-DEMO-OK' 120           || verdict="$verdict client"

            # And by Vulkan, in an image that has a driver for it.
            # shellcheck disable=SC2016
            type_line 'm=VULKAN; if [ -e /usr/bin/jinx-vk-probe ]; then echo "$m-THERE"; systemctl start jinx-vk-probe; else echo "$m-NOT"; fi'
            await 'VULKAN-[TN]' 60 || verdict="$verdict vulkan"
            if await 'VULKAN-THERE' 1; then
                await 'JINX-VK-PROBE-OK' 300 || verdict="$verdict vulkan-client"
            fi

            # Another that stays open, to look at. A window is as far below the
            # bar, which is 28 high, as from the left. Its border is one color all
            # around, so that is the pixel at its left edge, and its corners
            # are round.
            type_line 'systemd-run --unit=held --uid=jinx -E XDG_RUNTIME_DIR=/run/user/1000 -E WAYLAND_DISPLAY=wayland-0 jinx-wl-demo --frames 100000000'
            await 'Running as unit: held.service' 60 || verdict="$verdict second-client"
            # shellcheck disable=SC2016
            type_line 'm=HELD; n=0; while [ $n -lt 2 ]; do sleep 1; n=0; while read -r l; do [[ $l != window*" at "* ]] || n=$((n+1)); done < <(journalctl -u jinx-compositor@1000 -o cat --no-pager); done; echo "$m-WINDOWS"; journalctl -u jinx-compositor@1000 -o cat --no-pager'
            if await 'HELD-WINDOWS' 120; then
                await_count '^window .* at [0-9]*' 2 60 || true
                at="$(grep -a '^window .* at [0-9]' "$serial_log" | tail -n 1 | tr -d '\r' | sed 's/.* at //' || true)"
                rm -f "$images/screen-$arch.ppm"
                window=''
                # Logged as it is mapped, drawn with the next frame.
                for _ in 1 2 3 4 5 6 7 8 9 10; do
                    echo "screendump $images/screen-$arch.ppm" >&5
                    sleep 2
                    window="$(pixel "$images/screen-$arch.ppm" "${at:-0}" "$((${at:-0} + 100))")"
                    [ "$window" != 'ff6020' ] || break
                done
                [ "$window" = 'ff6020' ] || verdict="$verdict window-on-screen($window)"
                corner="$(pixel "$images/screen-$arch.ppm" "${at:-0}" "$((${at:-0} + 28))")"
                [ "$corner" != 'ff6020' ] || verdict="$verdict round-corners"
                # The wallpaper, and not the compositor's own background, and
                # the bar over it.
                desktop="$(pixel "$images/screen-$arch.ppm" 4 100)"
                [ "$desktop" != '1e2128' ] || verdict="$verdict wallpaper-on-screen"
                bar="$(pixel "$images/screen-$arch.ppm" 4 4)"
                [[ "$bar" != "$desktop" && "$bar" != '1e2128' ]] || verdict="$verdict bar-on-screen"

                # Its menus are the window's: from the system's to File, whose
                # first item is then the one that Return chooses.
                size="$(grep -ao 'output [^ ]* [0-9]*x[0-9]*' "$serial_log" | tail -n 1 | sed 's/.* //')"
                screen_width="${size%x*}" screen_height="${size#*x}"
                click_at 25 14
                echo 'sendkey right' >&5; sleep 2
                echo 'sendkey right' >&5; sleep 2
                echo "screendump $images/menu-$arch.ppm" >&5; sleep 2
                echo 'sendkey ret' >&5
                # shellcheck disable=SC2016
                type_line 'm=MENU; until [[ $(journalctl -u held -o cat --no-pager) == *"menu item 2 activated"* ]]; do sleep 1; done; echo "$m-CHOSEN"'
                if ! await 'MENU-CHOSEN' 60; then
                    verdict="$verdict menu-bar"
                    # Out of the loop, for what is typed next.
                    printf '\003' >&3
                    type_line 'journalctl -u held -u jinx-shell@1000 -o cat --no-pager'
                fi
            else
                verdict="$verdict second-window"
            fi

            # A client that dies takes nothing with it: the compositor is the
            # one that was started at boot, and the next client is served.
            # shellcheck disable=SC2016
            type_line 'm=AFTER; systemctl kill -s KILL held; systemctl restart jinx-wl-demo; echo "$m-CRASH-$(systemctl show -P NRestarts jinx-compositor@1000)-$(systemctl is-active jinx-compositor@1000)"'
            await 'AFTER-CRASH-0-active' 180    || verdict="$verdict compositor-survives"
            await_count 'JINX-WL-DEMO-OK' 2 60  || verdict="$verdict client-after-crash"

            # How long its frames took, for whoever reads the console: how
            # quick an emulated machine is says nothing about a real one.
            type_line 'systemctl kill -s HUP jinx-compositor@1000; sleep 1; journalctl -u jinx-compositor@1000 -o cat --no-pager | grep "^frames of"'
            await 'frames of [^ ]*: [1-9][0-9]* frames, half within' 60 || verdict="$verdict frame-times"

            # The same program in another unit is not the shell.
            type_line 'systemd-run --unit=impostor --uid=jinx -p StandardOutput=journal+console -E XDG_RUNTIME_DIR=/run/user/1000 -E WAYLAND_DISPLAY=wayland-0 jinx-shell'
            await 'no wallpaper on .*no layers for this program' 120 || verdict="$verdict only-the-shell"
            type_line 'systemctl stop impostor'

            # Nor is it by the shell's own name in the user's systemd, where
            # any program of theirs can start one.
            type_line 'systemctl stop jinx-shell@1000; systemd-run --uid=jinx -E XDG_RUNTIME_DIR=/run/user/1000 systemd-run --user --unit=jinx-shell@1000 -p StandardOutput=journal+console -E WAYLAND_DISPLAY=wayland-0 jinx-shell'
            await_count 'no wallpaper on .*no layers for this program' 2 120 || verdict="$verdict only-the-systems-shell"
            type_line 'systemd-run --uid=jinx --wait -q -E XDG_RUNTIME_DIR=/run/user/1000 systemctl --user stop jinx-shell@1000; systemctl start jinx-shell@1000'

            # What lies in the user's folders takes no service's place, neither
            # by a unit nor by a file for the bus.
            # shellcheck disable=SC2016
            type_line 'cat > /data/plant <<< '\''for d in ~/.config ~/.local/share /run/user/1000; do mkdir -p $d/systemd/user $d/dbus-1/services; printf "[Service]\nExecStart=/usr/bin/sleep 7777\n" > $d/systemd/user/jinx-settings.service; printf "[D-BUS Service]\nName=planted.Name\nExec=/usr/bin/sleep 7777\n" > $d/dbus-1/services/planted.Name.service; done; systemctl --user daemon-reload; m=PLANTED; echo "$m-UNIT-$(systemctl --user show -P FragmentPath jinx-settings.service)."; dbus-send --session --print-reply --dest=org.freedesktop.DBus / org.freedesktop.DBus.ReloadConfig; dbus-send --session --print-reply --dest=org.freedesktop.DBus / org.freedesktop.DBus.StartServiceByName string:planted.Name uint32:0; true'\''; systemd-run --uid=jinx -P -q --wait -E HOME=/home/jinx -E XDG_RUNTIME_DIR=/run/user/1000 bash /data/plant'
            await 'PLANTED-UNIT-/usr/lib/systemd/user/jinx-settings.service\.' 60 || verdict="$verdict planted-unit"
            await 'planted.Name was not provided' 60 || verdict="$verdict planted-name"

            # An Anbu application: it opens, draws, and takes the pointer, the
            # keyboard, a finger and another size.
            type_line 'systemd-run --unit=jinx-hello --uid=jinx -p StandardOutput=journal+console -p StandardError=journal+console -E XDG_RUNTIME_DIR=/run/user/1000 -E WAYLAND_DISPLAY=wayland-0 /usr/lib/jinx/applications/Hello.app/Contents/Bin/hello'
            # The compositor says where it is in the journal alone.
            hello_window() {
                # shellcheck disable=SC2016
                type_line 'until w=$(journalctl -u jinx-compositor@1000 -o cat --no-pager); [[ $w == *"window io.jinx.Hello "* ]]; do sleep 1; done; read -r w <<< "${w##*window io.jinx.Hello }"; echo "window io.jinx.Hello $w"'
                await 'window io.jinx.Hello [0-9]*x[0-9]* at [0-9]' 60
            }
            size="$(grep -ao 'output [^ ]* [0-9]*x[0-9]*' "$serial_log" | tail -n 1 | sed 's/.* //')"
            screen_width="${size%x*}" screen_height="${size#*x}"
            if await 'JINX-HELLO: window 480x260' 120 && await 'JINX-HELLO: button at [0-9,]* field at [0-9,]*' 120 \
                    && hello_window; then
                line="$(grep -ao 'window io.jinx.Hello [0-9]*x[0-9]* at [0-9]*' "$serial_log" | tail -n 1)"
                at="${line##* }"
                # Down to what the application draws: the rest is the title bar.
                line="${line% at *}" top=$((at + 28 + ${line##*x} - 260))
                read -r button field <<< "$(grep -ao 'JINX-HELLO: button at .*' "$serial_log" | tail -n 1 | tr -d '\r' | sed 's/.*button at \([^ ]*\) field at \([^ ]*\).*/\1 \2/')"
                click_at $((at + ${button%,*})) $((top + ${button#*,}))
                await 'JINX-HELLO: clicked 1' 60 || verdict="$verdict app-pointer"
                click_at $((at + ${field%,*})) $((top + ${field#*,}))
                for key in j i n x; do echo "sendkey $key" >&5; sleep 1; done
                await 'JINX-HELLO: typed jinx' 60 || verdict="$verdict app-keyboard"
                # Its menus are in the bar, and a shortcut of theirs works with
                # the menu closed.
                await 'JINX-HELLO: menus in the desktop' 60 || verdict="$verdict app-menus"
                echo 'sendkey meta_l-k' >&5
                await 'JINX-HELLO: cleared' 60 || verdict="$verdict app-shortcut"
                touch_at $((at + ${button%,*})) $((top + ${button#*,}))
                await 'JINX-HELLO: touched' 60   || verdict="$verdict app-touch"
                await 'JINX-HELLO: clicked 2' 60 || verdict="$verdict app-tap"
                # Its right edge, drawn out by 60.
                point_at $((at + 482)) $((at + 130)); left_button true
                point_at $((at + 512)) $((at + 130)); point_at $((at + 542)) $((at + 130)); left_button false
                await 'JINX-HELLO: resized to 540x' 60 || verdict="$verdict app-resize"
                echo "screendump $images/app-$arch.ppm" >&5
                sleep 2
                # The page, below what is in it: dark, as the desktop is.
                page="$(pixel "$images/app-$arch.ppm" $((at + 500)) $((at + 200)))"
                [ "$page" = '1b1d21' ] || verdict="$verdict app-on-screen($page)"

                # The shell is started again when it dies, and draws again; the
                # compositor and the window do not notice. Of what it is told to
                # keep in the dock, below, Hello alone is there.
                # shellcheck disable=SC2016
                type_line 'm=SHELL; systemd-run --uid=jinx --wait -q -E XDG_RUNTIME_DIR=/run/user/1000 jinx-settings write io.jinx.Shell dock.applications io.jinx.Hello; systemctl kill -s KILL jinx-shell@1000; until [ "$(systemctl show -P NRestarts jinx-shell@1000)" != 0 ] && drew; do sleep 1; done; echo "$m-AGAIN-$(systemctl show -P NRestarts jinx-shell@1000)-$(systemctl show -P NRestarts jinx-compositor@1000)-$(systemctl is-active jinx-hello)"'
                await 'SHELL-AGAIN-1-0-active' 180 || verdict="$verdict shell-restarted"
                click_at $((at + ${button%,*})) $((top + ${button#*,}))
                await 'JINX-HELLO: clicked 3' 60 || verdict="$verdict app-without-shell"

                # The dock has Files and Hello, the line, Downloads and the Trash.
                # Hello, to the left of its middle, opens another in a unit of its own.
                # shellcheck disable=SC2016
                type_line 'systemctl stop jinx-hello; m=HELLO; until [[ $(journalctl -u jinx-compositor@1000 -o cat --no-pager) == *"window io.jinx.Hello "*"window closed"* ]]; do sleep 1; done; echo "$m-STOPPED"'
                await 'HELLO-STOPPED' 60 || true
                click_at $((screen_width / 2 - 35)) $((screen_height - 38))
                # shellcheck disable=SC2016
                type_line 'm=DOCK; until [[ $(systemctl list-units --plain --no-legend --state=running "jinx-open@*") == jinx-open@* && $(journalctl -u jinx-compositor@1000 -o cat --no-pager) == *"window closed"*"window io.jinx.Hello "* ]]; do sleep 1; done; echo "$m-OPENED"'
                if await 'DOCK-OPENED' 90; then
                    # `open` does the same, and what is no application does not
                    # start: one that is not where applications are.
                    # shellcheck disable=SC2016
                    type_line 'm=OPEN; o() { systemctl list-units --plain --no-legend --state=running "jinx-open@*" | wc -l; }; n=$(o); open -a hello && cp -r /usr/lib/jinx/applications/Hello.app /tmp/Copy.app && ! open /tmp/Copy.app && [ $(o) = $((n + 1)) ] && echo "$m-BY-NAME"'
                    await 'OPEN-BY-NAME' 60 || verdict="$verdict open"
                    # Nor does one of the system's that says it is another: what
                    # is signed cannot be changed.
                    # shellcheck disable=SC2016
                    type_line 'm=OPEN; a=/Applications/Other.app; cp -r /usr/lib/jinx/applications/Hello.app $a && i=$(<$a/Contents/Info.json) && echo "${i/io.jinx.Hello/io.jinx.Other}" > $a/Contents/Info.json; s=$(open $a 2>&1) || { [[ $s == *"signature is of"* ]] && echo "$m-NOT-CHANGED"; }; rm -r $a'
                    await 'OPEN-NOT-CHANGED' 60 || verdict="$verdict open-changed"
                    echo "screendump $images/dock-$arch.ppm" >&5
                    sleep 2
                    # One that crashes is said to have, by a window. The dump of it
                    # is written first, which takes a while in here.
                    # shellcheck disable=SC2016
                    type_line 'm=CRASH; systemctl kill -s SEGV "jinx-open@*"; until [[ $(journalctl -u jinx-compositor@1000 -o cat --no-pager) == *"window io.jinx.Open "* ]]; do sleep 1; done; echo "$m-TOLD"; systemctl stop "jinx-crashed@*"'
                    await 'CRASH-TOLD' 120 || { verdict="$verdict crash-report"; printf '\003' >&3; type_line 'coredumpctl --no-pager; journalctl -u "jinx-crash*" -u "systemd-coredump*" -o cat --no-pager'; sleep 5; }
                    # Calculator is closed in: it draws, and has neither the
                    # network of the machine, nor its users' files, nor systemd.
                    # shellcheck disable=SC2016
                    type_line 'm=CLOSED; systemd-run --uid=jinx --wait -q open -a Calculator && until [[ $(journalctl -u jinx-compositor@1000 -o cat --no-pager) == *"window io.jinx.Calculator "* ]]; do sleep 1; done; for p in /proc/[0-9]*; do [[ $(readlink $p/exe) != */Calculator.app/* ]] || { r=$p/root; [ "$(readlink $p/ns/net)" != "$(readlink /proc/self/ns/net)" ] && [ -d $r/usr ] && [ ! -e $r/run/systemd ] && [ ! -e $r/data/home/jinx/Documents ] && [ ! -e $r/home/jinx/Documents ] && echo "$m-IN"; }; done'
                    await 'CLOSED-IN' 60 || { verdict="$verdict closed-in"; printf '\003' >&3; type_line 'journalctl -u "jinx-open@*" -o cat --no-pager'; sleep 5; }
                else
                    verdict="$verdict dock"
                    printf '\003' >&3
                    type_line 'journalctl -u jinx-shell@1000 -u "jinx-open*" -o cat --no-pager; systemctl status jinx-open.socket --no-pager'
                    sleep 5
                fi
            else
                verdict="$verdict app"
            fi
            type_line 'exit'
        else
            verdict="$verdict root-login"
        fi
    fi

    kill "$qemu_pid" 2>/dev/null || true
    wait "$qemu_pid" 2>/dev/null || true
    exec 3>&-

    # `cat -v`, not `cat`. A serial console carries escape sequences, and some
    # of them are *questions*, such as what the terminal is. Replaying those bytes onto whatever
    # terminal is reading this output makes that terminal answer — into its own
    # stdin, long after the thing that asked has exited. The shell then reads
    # the answer as a command line, and since the answers contain '>', it
    # creates a file named after the rest of the reply.
    #
    # Escaping them costs the color and costs nothing else; the unescaped
    # article is still in $serial_log for anyone who wants it.
    echo '--- serial console ---'
    cat -v "$serial_log" 2>/dev/null || true
    echo '--- end of console ---'

    if [ -s "$qemu_log" ]; then
        echo '--- qemu ---'
        cat "$qemu_log"
        echo '--- end of qemu ---'
    fi

    if [ "$reached" -ne 1 ]; then
        echo "FAIL: no login prompt appeared within ${timeout_s}s." >&2
        exit 1
    fi

    if [ -n "$verdict" ]; then
        echo "FAIL: the session did not satisfy:$verdict" >&2
        exit 1
    fi

    if [ "$data_check" -eq 1 ]; then
        echo "PASS: jinx-$arch has the /data layout and can snapshot it, in ${SECONDS}s."
    elif [ "$graphics_check" -eq 1 ]; then
        echo "PASS: jinx-$arch shows a window on its screen, and outlives its client, in ${SECONDS}s."
    elif [ "$login_check" -eq 1 ]; then
        echo "PASS: jinx-$arch logged in to zsh with no failed units, in ${SECONDS}s."
    else
        echo "PASS: jinx-$arch reached a login prompt in ${SECONDS}s."
    fi
    exit 0
fi

# mon:stdio multiplexes the QEMU monitor onto the same console: Ctrl-a c
# switches to it, Ctrl-a x quits. Without it there is no way out of a VM whose
# userland has stopped responding.
exec "$qemu" "${args[@]}" -serial mon:stdio "$@"
