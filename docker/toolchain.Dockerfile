# syntax=docker/dockerfile:1.10
#
# Phase 1 — the toolchain.
#
# Two kinds of stage live here:
#
#   llvm      Architecture-independent. One Clang/LLD, prebuilt by the LLVM project,
#             that targets every JinX architecture.
#
#   toolchain Per architecture, selected with --build-arg JINX_ARCH. Linux
#             headers -> binutils -> mini-GCC -> glibc -> LLVM runtimes.
#             BuildKit caches each (stage, build-arg) pair separately, so
#             building arm64 does not invalidate x86_64.
#
# Each script is copied in immediately before the stage that runs it, never as
# one bulk COPY. That is deliberate: editing build-sysroot.sh must not
# invalidate the LLVM layer above it.
#
# Long compiles live in cache mounts, not in layers: the image ends up holding
# the *installed* toolchain and sysroots, not multi-gigabyte object trees. The
# sysroot stage does not resume an interrupted build: each object dir carries
# a completion stamp, and a tree without one is discarded rather than built on,
# because resuming into a half-configured GCC is how every later attempt comes to
# die on `cannot execute 'cc1'`.
#
# Build via ./scripts/build.sh toolchain — it wires up the
# `sources` build context that seeds the download cache.

ARG HOST_TOOLS_IMAGE=jinx/host-tools:dev

FROM ${HOST_TOOLS_IMAGE} AS toolchain-base
COPY toolchain/scripts/jinx-toolchain-lib.sh toolchain/scripts/jinx-seed-sources \
     /usr/local/lib/jinx/scripts/
RUN chmod +x /usr/local/lib/jinx/scripts/jinx-seed-sources \
 && ln -sf /usr/local/lib/jinx/scripts/jinx-seed-sources /usr/local/bin/jinx-seed-sources

# ---------------------------------------------------------------------------
# LLVM / Clang / LLD — the only stage both architectures share.
# ---------------------------------------------------------------------------
FROM toolchain-base AS llvm

COPY toolchain/scripts/install-llvm.sh /usr/local/lib/jinx/scripts/
RUN --mount=type=bind,from=sources,target=/sources-seed,ro \
    --mount=type=cache,target=/sources,sharing=locked \
    --mount=type=cache,target=/build,sharing=locked \
    chmod +x /usr/local/lib/jinx/scripts/install-llvm.sh \
 && jinx-seed-sources && /usr/local/lib/jinx/scripts/install-llvm.sh

ENV PATH=/opt/jinx/toolchain/bin:$PATH

# ---------------------------------------------------------------------------
# Per-architecture sysroot.
#
#   ./scripts/build.sh toolchain --arch x86_64
#
# The recipe is byte-identical for both architectures — JINX_ARCH is the only
# input. If a step ever needs an `if arm64` branch, that is a design smell worth
# arguing about before writing it.
# ---------------------------------------------------------------------------
FROM llvm AS toolchain

ARG JINX_ARCH=arm64
ENV JINX_ARCH=${JINX_ARCH}

COPY toolchain/scripts/build-sysroot.sh /usr/local/lib/jinx/scripts/
RUN --mount=type=bind,from=sources,target=/sources-seed,ro \
    --mount=type=cache,target=/sources,sharing=locked \
    --mount=type=cache,target=/build,sharing=locked \
    chmod +x /usr/local/lib/jinx/scripts/build-sysroot.sh \
 && jinx-seed-sources && /usr/local/lib/jinx/scripts/build-sysroot.sh "${JINX_ARCH}"

# ---------------------------------------------------------------------------
# Phase 1 acceptance gate.
# ---------------------------------------------------------------------------
FROM toolchain AS toolchain-verify

COPY toolchain/scripts/toolchain-sanity.sh /usr/local/lib/jinx/scripts/
RUN --mount=type=cache,target=/build,sharing=locked \
    chmod +x /usr/local/lib/jinx/scripts/toolchain-sanity.sh \
 && /usr/local/lib/jinx/scripts/toolchain-sanity.sh "${JINX_ARCH}"
