#!/usr/bin/env bash
# Builds src/Compositor and what goes with it and tests them, on the host's
# architecture. What follows is passed to docker's build. All is tried, and what
# failed is listed at the end.
set -euo pipefail
cd "$(dirname "$0")/.."
docker buildx build --load --file docker/compositor-test.Dockerfile --tag jinx/compositor-test "$@" .
# How an application is closed in needs a kernel's namespaces, which a build has not
# and a user has: in the image that was built, as nobody special there.
docker run --rm --init --security-opt seccomp=unconfined --security-opt systempaths=unconfined \
    --security-opt apparmor=unconfined jinx/compositor-test bash -euc '
        useradd --create-home tester
        install -m 4755 /usr/bin/id /usr/bin/id-as-root
        # What the one that reads the log is shown.
        mkdir -p /var/log/journal
        [ -s /etc/machine-id ] || echo 0123456789abcdef0123456789abcdef > /etc/machine-id
        cd /work
        confine=/work/Sandbox/target/release/jinx-confine
        jinx-try Sandbox "runuser -u tester -- tests/escape.sh $confine" "runuser -u tester -- tests/all-files.sh $confine"
        jinx-try Gate "runuser -u tester -- tests/gate.sh target/release/jinx-gate $confine /work/Settings/target/release/jinx-settings" \
            "runuser -u tester -- tests/paste.sh target/release/jinx-gate $confine /work/Compositor/target/release/jinx-compositor /work/Compositor/target/release/compositor-test-client"
        install -D -t /usr/lib/jinx Glance/target/release/jinx-glance-maker GlanceService/tests/hostile.py
        jinx-try GlanceService "runuser -u tester -- env HOME=/home/tester tests/glances.sh target/release/jinx-glances /usr/lib/jinx/jinx-glance-maker $confine /usr/lib/jinx/hostile.py"
        install -D -t /usr/lib/jinx Beacon/target/release/jinx-beacon-reader
        jinx-try Beacon "runuser -u tester -- env HOME=/home/tester tests/beacon.sh target/release/jinx-beacon /usr/lib/jinx/jinx-beacon-reader $confine /work/Settings/target/release/jinx-settings"
        jinx-try --report'
# Disks, which are files behind loop devices, and only an administrator mounts.
docker run --rm --init --network none --cap-add SYS_ADMIN --cap-add MKNOD --device-cgroup-rule 'b 7:* rmw' --device-cgroup-rule 'c 10:237 rmw' \
    --security-opt seccomp=unconfined --security-opt apparmor=unconfined --security-opt systempaths=unconfined jinx/compositor-test bash -euc '
        jinx-try Disks "tests/disks.sh target/release/jinx-disks /work/Installer/target/release/jinx-installer /work/BundleTool/target/release/jinx-bundle /recipes"
        jinx-try --report'
# And the network, whose computers are namespaces that only an administrator makes. One of
# the container's own is all that is touched.
docker run --rm --init --network none --cap-add NET_ADMIN --cap-add SYS_ADMIN --security-opt seccomp=unconfined \
    --security-opt apparmor=unconfined jinx/compositor-test bash -euc '
        jinx-try Network "for _ in 1 2 3; do tests/network.sh target/release/jinx-network /recipes; done"
        jinx-try Nearby "for _ in 1 2 3; do tests/nearby.sh target/release/jinx-nearby /recipes; done"
        jinx-try Printing "for _ in 1 2 3; do tests/printing.sh target/release/jinx-printing /work/Nearby/target/release/jinx-nearby /usr/local/bin/ippeveprinter /recipes; done"
        jinx-try --report'
