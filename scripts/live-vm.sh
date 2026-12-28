#!/usr/bin/env bash
# JinX in a window on this machine, with programs replaced as it runs.
#
#   scripts/live-vm.sh start [<image>]          boot it (out/jinx-<arch>.img)
#   scripts/live-vm.sh push <program> <file>    run this build of jinx-shell,
#                                               jinx-compositor or jinx-hello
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
set -euo pipefail

here="$PWD"
cd "$(dirname "$0")/.."

live="$PWD/out/live"
console="$live/console" log="$live/console.log" monitor="$live/monitor"
size=1920x1080
programs='jinx-shell jinx-compositor jinx-hello'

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

    # QEMU's View menu has "Zoom To Fit" for a window of another size; one that
    # starts with it is small on a Mac, whatever its screen is.
    local accel=kvm display=gtk,zoom-to-fit=on
    [ "$(uname -s)" != Darwin ] || { accel=hvf; display=cocoa; }

    mkdir -p "$live/files"
    rm -f "$console" "$monitor"
    : > "$log"
    # Each program has an address in the guest's network, where this is read.
    for name in $programs; do
        forward="$forward,guestfwd=tcp:10.0.2.100:$(port_of "$name")-cmd:cat '$live/files/$name'"
    done

    # On a Retina screen QEMU's window has the guest's pixels as they are, half
    # as large as a Mac's. In an application that knows of no such screens, macOS
    # draws it twice as large.
    if [ "$(uname -s)" = Darwin ]; then
        local app="$live/JinX.app/Contents"
        mkdir -p "$app/MacOS"
        cp -f "$(command -v "$qemu")" "$app/MacOS/JinX"
        cat > "$app/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>io.jinx.live-vm</string>
<key>CFBundleName</key><string>JinX</string>
<key>CFBundleExecutable</key><string>JinX</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>NSHighResolutionCapable</key><false/>
</dict></plist>
PLIST
        qemu="$app/MacOS/JinX"
    fi

    "$qemu" -name JinX -L "$share" -machine "$machine" -accel "$accel" -cpu host -smp 4 -m 4096 \
        -drive "if=pflash,format=raw,unit=0,readonly=on,file=$share/$firmware" \
        -drive "if=none,id=root,format=raw,snapshot=on,file=$image" \
        -device virtio-blk-pci,drive=root,bootindex=0 \
        -device virtio-rng-pci \
        -netdev "user,id=net0,restrict=on$forward" -device virtio-net-pci,netdev=net0 \
        -vga none -device virtio-gpu-pci,xres=${size%x*},yres=${size#*x} \
        -device virtio-keyboard-pci -device virtio-tablet-pci \
        -display "$display" \
        -chardev "socket,id=console,path=$console,server=on,wait=off,logfile=$log" -serial chardev:console \
        -chardev "socket,id=monitor,path=$monitor,server=on,wait=off" -mon chardev=monitor \
        -pidfile "$live/pid" > "$live/qemu.log" 2>&1 < /dev/null &
    disown
    sleep 1
    mark=0
    await 180 'login:' || die "no login prompt; see $log"
    mark; type_line root
    await 30 'Password' || die 'it asks for no password'
    mark; type_line "${JINX_ROOT_PASSWORD:-jinx}"
    await 30 'root@' || die 'no login as root'
    # The network is this script's alone: there is nothing to give an address.
    run 'stty -echo; for d in /sys/class/net/*; do d=${d##*/}; [ $d = lo ] || { ip link set $d up; ip address add 10.0.2.15/24 dev $d; }; done; mkdir -p /data/live'
    run 'systemctl is-active jinx-compositor jinx-shell' || die 'the desktop is not up'
}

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
    [ "$1" != jinx-compositor ] || more=" --size $size"
    # What the dock opens is a template beside the service.
    run "s=/usr/lib/systemd/system; for u in $1.service $1@.service; do [ -e \$s/\$u ] || continue; d=/run/systemd/system/\$u.d; mkdir -p \$d; c=\$(while read -r l; do [[ \$l != ExecStart=* ]] || echo \"\$l\"; done < \$s/\$u); printf '[Service]\\nExecStart=\\n%s\\n' \"\${c/\\/usr\\/bin\\/$1//data/live/$1}$more\" > \$d/live.conf; done; systemctl daemon-reload"
    # An application is only for the next time it is opened.
    [ "$1" = jinx-hello ] || run "systemctl restart $1 && systemctl is-active $1"
}

reset() {
    local name
    for name in ${1:-$programs}; do
        port_of "$name" >/dev/null
        run "f=/run/systemd/system/$name.service.d/live.conf; [ ! -e \$f ] || { rm -f \$f /run/systemd/system/$name@.service.d/live.conf; systemctl daemon-reload; systemctl try-restart $name; }"
    done
}

screenshot() {
    [ $# -eq 1 ] || die 'screenshot <file.png>'
    is_running || die 'no VM is running'
    set -- "$(from_here "$1")"
    rm -f "$1"
    printf 'screendump "%s" -f png\n' "$1" | nc -U -w 1 "$monitor" >/dev/null
    [ -s "$1" ] || die 'no picture was made'
}

mark=0
case "${1:-}" in
    start|push|reset|screenshot) command="$1"; shift; "$command" "$@" ;;
    run)  [ $# -eq 2 ] || die "run '<command>'"; run "$2" ;;
    stop) if is_running; then kill "$(cat "$live/pid")"; fi ;;
    *)    sed -n '2,21p' "$0" | sed 's/^# \{0,1\}//'; [ "${1:-}" = --help ] || exit 1 ;;
esac
