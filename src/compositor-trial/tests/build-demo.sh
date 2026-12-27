#!/usr/bin/env bash
# Builds base/recipes/jinx-wl-demo for this machine.
# usage: build-demo.sh <demo.c> <protocol directory> <program>
set -euo pipefail
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
sources=()
for protocol in "$(pkg-config --variable=pkgdatadir wayland-protocols)/stable/xdg-shell/xdg-shell.xml" "$2"/*.xml; do
    name=$(basename "$protocol" .xml)
    wayland-scanner client-header "$protocol" "$work/$name-client-protocol.h"
    wayland-scanner private-code "$protocol" "$work/$name-protocol.c"
    sources+=("$work/$name-protocol.c")
done
read -ra flags <<< "$(pkg-config --cflags --libs wayland-client xkbcommon)"
clang -O2 -std=c11 -I"$work" "$1" "${sources[@]}" "${flags[@]}" -o "$3"
