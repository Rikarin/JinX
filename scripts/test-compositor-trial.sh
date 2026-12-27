#!/usr/bin/env bash
# Builds src/compositor-trial and tests it, on the host's architecture. What
# follows is passed to docker.
set -euo pipefail
cd "$(dirname "$0")/.."
exec docker buildx build --load --file docker/compositor-trial.Dockerfile --tag jinx/compositor-trial "$@" .
