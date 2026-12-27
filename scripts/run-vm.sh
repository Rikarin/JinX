#!/usr/bin/env bash
# Boots out/jinx-<arch>.img in QEMU, in a container.
#
#   scripts/run-vm.sh [--arch arm64|x86_64] [--vnc]
#                     [--check | --login-check | --data-check |
#                      --graphics-check [seconds]]
#
# With no check, the serial console is this terminal: log in as jinx, and leave
# with Ctrl-A X. --vnc also shows the screen, at vnc://127.0.0.1:5900.
set -euo pipefail

cd "$(dirname "$0")/.."

case "$(uname -m)" in
    arm64|aarch64) arch=arm64 ;;
    *)             arch=x86_64 ;;
esac
pass=()
ports=()
unattended=0

while [ $# -gt 0 ]; do
    case "$1" in
        --arch) [ $# -gt 1 ] || { echo 'run-vm.sh: --arch needs a value' >&2; exit 1; }
                arch="$2"; shift ;;
        --vnc)  pass+=(--vnc); ports=(-p 127.0.0.1:5900:5900) ;;
        --check|--login-check|--data-check|--graphics-check)
                unattended=1; pass+=("$1")
                case "${2:-}" in [0-9]*) pass+=("$2"); shift ;; esac ;;
        -h|--help) sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *)      echo "run-vm.sh: unknown argument '$1' (see --help)" >&2; exit 1 ;;
    esac
    shift
done

[ -f "out/jinx-$arch.img" ] || {
    echo "run-vm.sh: out/jinx-$arch.img is not there; build it with scripts/build.sh all --arch $arch" >&2
    exit 1
}

docker buildx build --file docker/vm.Dockerfile --target vm --tag jinx/vm:dev --load .

if [ "$unattended" -eq 1 ]; then mode=(--init); else mode=(-it); fi
# Hardware virtualization when the host has it to give; emulation otherwise.
[ ! -e /dev/kvm ] || mode+=(--device /dev/kvm)

exec docker run --rm "${mode[@]}" ${ports[@]+"${ports[@]}"} \
    -v "$PWD/out:/images" jinx/vm:dev "$arch" ${pass[@]+"${pass[@]}"}
