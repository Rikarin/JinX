#!/usr/bin/env bash
# Builds src/Compositor and what goes with it and tests them, on the host's
# architecture. What follows is passed to docker's build.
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
        confine=Sandbox/target/release/jinx-confine
        runuser -u tester -- Sandbox/tests/escape.sh "$confine"
        runuser -u tester -- Sandbox/tests/all-files.sh "$confine"
        runuser -u tester -- Gate/tests/gate.sh Gate/target/release/jinx-gate "$confine" Settings/target/release/jinx-settings'
