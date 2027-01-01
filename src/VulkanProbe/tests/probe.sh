#!/usr/bin/env bash
# The probe on a driver that draws on the processor: what it shows is on the
# screen, and with no driver or no compositor it says that it failed.
# usage: probe.sh <jinx-compositor> <jinx-vk-probe>
set -euo pipefail
# shellcheck source=src/Compositor/tests/common.sh
. "$(dirname "$0")/../../Compositor/tests/common.sh"
probe=$2

"$probe" --frames 10 > "$work/said" 2>&1 || fail 'the probe failed'
grep -q '^JINX-VK-PROBE: device llvmpipe' "$work/said" || fail 'not the driver that was meant'
[ "$(tail -n 1 "$work/said")" = JINX-VK-PROBE-OK ] || fail 'no verdict'
"$probe" --no-window > "$work/said" || fail 'the probe failed with no window'

"$probe" --frames 100000000 > "$work/said" 2>&1 &
shown=$!
# The red and the blue of its color, whichever frame it is at, as sRGB has them.
seen() { shot probe; [[ "$(pixel probe 640 400)" == 26??a6 ]]; }
wait_for seen
kill -9 "$shown"
wait "$shown" 2> /dev/null || true

! VK_DRIVER_FILES=/nonexistent "$probe" --no-window > "$work/said" 2>&1 || fail 'well with no driver'
grep -q '^JINX-VK-PROBE-FAILED' "$work/said" || fail 'nothing said of no driver'
! WAYLAND_DISPLAY=nonexistent "$probe" > "$work/said" 2>&1 || fail 'well with no compositor'
grep -q '^JINX-VK-PROBE-FAILED' "$work/said" || fail 'nothing said of no compositor'

stop
echo 'probe: shown on the screen, and failed where it had to'
