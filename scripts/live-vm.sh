#!/usr/bin/env bash
# JinX in a window on this machine, with programs replaced as it runs.
#
#   scripts/live-vm.sh start [<image>]          boot it (out/jinx-<arch>.img)
#   scripts/live-vm.sh push <program> <file>    run this build of jinx-shell,
#                                               jinx-compositor, jinx-settings
#                                               or an application (jinx-files)
#   scripts/live-vm.sh reset [<program>]        run the image's own again
#   scripts/live-vm.sh run '<command>'          as root, in the guest
#   scripts/live-vm.sh screenshot <file.png>
#   scripts/live-vm.sh stop
#
# For development only, and nothing in the image is made for it. It needs QEMU
# on the host, unlike all else here: a container has neither the window nor the
# processor's virtualization, without which it is several times slower. The
# architecture is the host's.
#
# /usr is read-only, so a build that is pushed lies in /data/live, and a drop-in
# in /run has the unit start it. The guest's commands go over its serial
# console, and a file over a connection that QEMU answers itself: the guest
# reaches nothing else, and no port is open here. What the guest writes is gone
# when it stops.
#
# A program that crashes leaves its memory in /data/cores, which the image alone
# does not keep: passwords may be in it.
set -euo pipefail

here="$PWD"
cd "$(dirname "$0")/.."

live="$PWD/out/live"
console="$live/console" log="$live/console.log" monitor="$live/monitor" qmp="$live/qmp"
# On a Mac the window has a pixel of the guest to each of the screen's, of which
# there are two to a unit.
size=1920x1080 scale=1
[ "$(uname -s)" != Darwin ] || { size=3840x2160; scale=2; }
applications='jinx-activity-monitor jinx-calculator jinx-chess jinx-console jinx-files jinx-hello jinx-meters jinx-scanner jinx-system-settings jinx-terminal jinx-text-edit'
programs="jinx-shell jinx-compositor jinx-settings jinx-sound jinx-network jinx-bluetooth jinx-nearby jinx-disks jinx-printing jinx-power-mode $applications"

die() { echo "live-vm.sh: $*" >&2; exit 1; }
is_running() { [ -s "$live/pid" ] && kill -0 "$(cat "$live/pid")" 2>/dev/null; }

# <seconds> <text>: in what the console has said since it was marked.
await() {
    local until_t=$((SECONDS + $1)) said
    while [ "$SECONDS" -le "$until_t" ]; do
        said="$(tail -c "+$((mark + 1))" "$log")"
        case "$said" in *"$2"*) return 0 ;; esac
        is_running || die "the VM is gone; see $live/qemu.log"
        sleep 0.2
    done
    return 1
}
# A path as the caller meant it.
from_here() { case "$1" in /*) echo "$1" ;; *) echo "$here/$1" ;; esac; }
mark() { mark="$(($(wc -c < "$log")))"; }
type_line() { printf '%s\r' "$1" | nc -U -w 1 "$console" >/dev/null; }

# Runs a command, prints what it said, and has its status. The guest puts the
# marks together, so that the echo of the command is never taken for them.
run() {
    is_running || die 'no VM is running; start one first'
    local id="$$$RANDOM" said status
    mark
    type_line "m=LIVE; echo \$m-BEGIN-$id; { $1; }; echo \$m-END-\$?-$id\"\"."
    await "${2:-60}" "-$id." || die "no answer to: $1"
    said="$(tail -c "+$((mark + 1))" "$log" | tr -d '\r')"
    said="${said#*LIVE-BEGIN-"$id"}"
    said="${said%-"$id".*}"
    status="${said##*LIVE-END-}"
    said="${said%LIVE-END-*}"
    printf '%s' "${said#?}"
    return "$status"
}

# <program>: 7001 and on, in the order of the list.
port_of() {
    local port=7001 name
    for name in $programs; do
        [ "$name" != "$1" ] || { echo "$port"; return 0; }
        port=$((port + 1))
    done
    die "no program '$1'; there are $programs"
}

# Gives QEMU's window on a Mac the size of the screen in units, and lets it be
# dragged to another. Else QEMU sizes it anew by the monitor it takes it to be on,
# twice as large at times. The terminal needs leave to control the computer for
# this; without it the window is as QEMU makes it.
fit() {
    osascript - "$1" $((${size%x*} / scale)) $((${size#*x} / scale + 32)) > /dev/null 2>&1 << 'END' || echo 'the window could not be sized; see View > Zoom To Fit' >&2
on run {qemu, wide, high}
    tell application "System Events" to tell (first process whose unix id is (qemu as integer))
        repeat 50 times
            if exists window 1 then exit repeat
            delay 0.1
        end repeat
        set fitting to menu item "Zoom To Fit" of menu 1 of menu bar item "View" of menu bar 1
        if value of attribute "AXMenuItemMarkChar" of fitting is missing value then click fitting
        set size of window 1 to {wide as integer, high as integer}
    end tell
end run
END
}

start() {
    ! is_running || die 'it is running already'
    local arch qemu machine firmware image name forward='' share
    case "$(uname -m)" in
        arm64|aarch64) arch=arm64 qemu=qemu-system-aarch64 machine=virt firmware=edk2-aarch64-code.fd ;;
        *)             arch=x86_64 qemu=qemu-system-x86_64 machine=q35 firmware=edk2-x86_64-code.fd ;;
    esac
    command -v "$qemu" >/dev/null || die "$qemu is needed on this machine"
    image="$PWD/out/jinx-$arch.img"
    [ $# -eq 0 ] || image="$(from_here "$1")"
    [ -f "$image" ] || die "$image is not there; build it with scripts/build.sh all --arch $arch"
    share="$(dirname "$(command -v "$qemu")")/../share/qemu"
    [ -f "$share/$firmware" ] || die "QEMU's firmware is not at $share/$firmware"

    # One that starts with zoom-to-fit is small on a Mac, whatever its screen is:
    # there it is turned on once the window is open (fit).
    # It is heard, and has no microphone: this machine would ask for its own.
    local accel=kvm display=gtk,zoom-to-fit=on sound=pipewire
    [ "$(uname -s)" != Darwin ] || { accel=hvf; display=cocoa; sound=coreaudio; }

    mkdir -p "$live/files"
    rm -f "$console" "$monitor" "$qmp"
    : > "$log"
    # Each program has an address in the guest's network, where this is read.
    for name in $programs; do
        forward="$forward,guestfwd=tcp:10.0.2.100:$(port_of "$name")-cmd:cat '$live/files/$name'"
    done

    "$qemu" -name JinX -machine "$machine" -accel "$accel" -cpu host -smp 4 -m 4096 \
        -drive "if=pflash,format=raw,unit=0,readonly=on,file=$share/$firmware" \
        -drive "if=none,id=root,format=raw,snapshot=on,file=$image" \
        -device virtio-blk-pci,drive=root,bootindex=0 \
        -device virtio-rng-pci \
        -netdev "user,id=net0,restrict=on$forward" -device virtio-net-pci,netdev=net0 \
        -vga none -device virtio-gpu-pci,xres=${size%x*},yres=${size#*x} \
        -device virtio-keyboard-pci -device virtio-tablet-pci \
        -audiodev "$sound,id=sound" -device virtio-sound-pci,audiodev=sound,streams=1 \
        -display "$display" \
        -chardev "socket,id=console,path=$console,server=on,wait=off,logfile=$log" -serial chardev:console \
        -chardev "socket,id=monitor,path=$monitor,server=on,wait=off" -mon chardev=monitor \
        -qmp "unix:$qmp,server=on,wait=off" \
        -pidfile "$live/pid" > "$live/qemu.log" 2>&1 < /dev/null &
    disown
    sleep 1
    [ "$(uname -s)" != Darwin ] || fit "$!"
    mark=0
    await 180 'login:' || die "no login prompt; see $log"
    mark; type_line root
    await 30 'Password' || die 'it asks for no password'
    mark; type_line "${JINX_ROOT_PASSWORD:-jinx}"
    await 30 'root@' || die 'no login as root'
    # The network gives an address, which an image from before #41 does not ask for.
    run 'stty -echo; systemctl -q is-active systemd-networkd || for d in /sys/class/net/*; do d=${d##*/}; [ $d = lo ] || { ip link set $d up; ip address add 10.0.2.15/24 dev $d; }; done; mkdir -p /data/live'
    # What crashes is in `coredumpctl`. An image from before that has it in
    # /data/cores, also what has a read-only system around it, as the shell.
    run "[ -e /usr/lib/systemd/systemd-coredump ]" || {
        run "mkdir -p /data/cores && chmod 1733 /data/cores && echo '/data/cores/%e.%p.%t' > /proc/sys/kernel/core_pattern" || die 'crashes are not kept'
        run "for u in /usr/lib/systemd/system/jinx-*.service; do d=/run/systemd/system/\${u##*/}.d; mkdir -p \$d; printf '[Service]\\nReadWritePaths=/data/cores\\n' > \$d/cores.conf; done; systemctl daemon-reload; systemctl try-restart jinx-shell@1000" || die 'crashes are not kept'
    }
    # What is pushed is for a desktop that is open: nobody has to log in for it. Who
    # logs out of it sees the login window.
    run 'jinx-login open jinx' || die 'the desktop does not open'
    # As sharp and as large as on the machine the window is on.
    [ "$scale" = 1 ] || {
        start_with jinx-compositor /usr/bin/jinx-compositor " --size $size --scale $scale"
        run 'systemctl restart jinx-compositor@1000 jinx-shell@1000'
    }
    run 'systemctl is-active jinx-compositor@1000 jinx-shell@1000' || die 'the desktop is not up'
}

# <program>: whose systemd has its unit, the system's or the user's own.
manager_of() { case "$1" in jinx-settings|jinx-sound) echo user ;; *) echo system ;; esac; }
# <program>: the unit it is the program of, and that of the desktop that is open.
file_of() { case "$1" in jinx-shell|jinx-compositor) echo "$1@" ;; *) echo "$1" ;; esac; }
unit_of() { case "$1" in jinx-shell|jinx-compositor) echo "$1@1000" ;; *) echo "$1" ;; esac; }
# <program> <arguments of systemctl>: what asks that one.
control() {
    case "$(manager_of "$1")" in
        user) echo "systemd-run --uid=jinx -P -q --wait -E XDG_RUNTIME_DIR=/run/user/1000 systemctl --user $2" ;;
        *)    echo "systemctl $2" ;;
    esac
}

# <program> <path> [<options>]: what its unit starts, until the VM stops.
start_with() {
    run "s=/usr/lib/systemd/$(manager_of "$1"); for u in $(file_of "$1").service; do [ -e \$s/\$u ] || continue; d=/run/systemd/$(manager_of "$1")/\$u.d; mkdir -p \$d; c=\$(while read -r l; do [[ \$l != ExecStart=* ]] || echo \"\$l\"; done < \$s/\$u); printf '[Service]\\nExecStart=\\n%s\\n' \"\${c/\\/usr\\/bin\\/$1/$2}${3:-}\" > \$d/live.conf; done; $(control "$1" daemon-reload)"
}

# <program>: whether it is an application.
is_application() { case " $applications " in *" $1 "*) return 0 ;; esac; return 1; }
# <application>: has the guest set `its` to the program in its bundle.
find_program() { echo "its=\$(echo /usr/lib/jinx/applications/*.app/Contents/Bin/${1#jinx-}); [ -f \"\$its\" ]"; }

push() {
    [ $# -eq 2 ] || die 'push <program> <file>'
    local port sum
    set -- "$1" "$(from_here "$2")"
    port="$(port_of "$1")"
    [ -f "$2" ] || die "$2 is not there"
    is_running || die 'no VM is running; start one first'
    cp "$2" "$live/files/$1"
    sum="$(shasum -a 256 "$2")"
    # A program that runs cannot be written over, but its name can be given away.
    run "cat < /dev/tcp/10.0.2.100/$port > /data/live/$1.new && echo '${sum%% *}  /data/live/$1.new' | sha256sum -c --quiet && chmod 755 /data/live/$1.new && mv /data/live/$1.new /data/live/$1" 120 \
        || die "$1 did not arrive whole"
    # The screen stays as it was started, whichever monitor the window is on.
    local more=''
    [ "$1" != jinx-compositor ] || more=" --size $size --scale $scale"
    # An application is a copy of its bundle from the next time it is opened, with
    # the program in it. `open` starts nothing that is not signed: this guest has
    # who signs what is pushed, and trusts them until its disk is gone.
    if is_application "$1"; then
        run '[ -d /data/live/identity ] || { jinx-bundle identity /data/live/identity --name Live && install -D -m 644 /data/live/identity/root.pem /var/lib/jinx-pki/roots/live.pem; }' > /dev/null \
            || die 'the guest cannot sign applications; is its image older than jinx-bundle?'
        reset "$1"
        run "$(find_program "$1") && of=\${its%/Contents/*} && new=/data/live/applications/\${of##*/} && rm -rf \"\$new\" && mkdir -p /data/live/applications && cp -r \"\$of\" \"\$new\" && cp /data/live/$1 \"\$new\${its#\"\$of\"}\" && { jinx-bundle sign --system --identity /data/live/identity \"\$new\" 2> /dev/null || jinx-bundle sign --identity /data/live/identity \"\$new\"; } && mount --bind \"\$new\" \"\$of\""
        return
    fi
    start_with "$1" "/data/live/$1" "$more"
    run "$(control "$1" "restart $(unit_of "$1")") && $(control "$1" "is-active $(unit_of "$1")")"
}

reset() {
    local name
    for name in ${1:-$programs}; do
        port_of "$name" >/dev/null
        if is_application "$name"; then
            # Lazily: one that is open goes on until it is closed.
            run "$(find_program "$name") && umount -l \"\${its%/Contents/*}\" 2> /dev/null; true"
            continue
        fi
        run "f=/run/systemd/$(manager_of "$name")/$(file_of "$name").service.d/live.conf; [ ! -e \$f ] || { rm -f \$f; $(control "$name" daemon-reload); $(control "$name" "try-restart $(unit_of "$name")"); }"
    done
}

screenshot() {
    [ $# -eq 1 ] || die 'screenshot <file.png>'
    is_running || die 'no VM is running'
    set -- "$(from_here "$1")"
    rm -f "$1"
    printf 'screendump "%s" -f png\n' "$1" | nc -U -w 1 "$monitor" >/dev/null
    # It is written while others work, and is whole with its last chunk.
    local tries=0
    until [ "$(tail -c 8 "$1" 2> /dev/null | head -c 4)" = IEND ]; do
        tries=$((tries + 1))
        [ "$tries" -lt 100 ] || die 'no picture was made'
        sleep 0.2
    done
}

mark=0
case "${1:-}" in
    start|push|reset|screenshot) command="$1"; shift; "$command" "$@" ;;
    run)  [ $# -eq 2 ] || die "run '<command>'"; run "$2" ;;
    stop) if is_running; then kill "$(cat "$live/pid")"; fi ;;
    *)    sed -n '2,25p' "$0" | sed 's/^# \{0,1\}//'; [ "${1:-}" = --help ] || exit 1 ;;
esac
