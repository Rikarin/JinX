# syntax=docker/dockerfile:1.10
#
# Phase 2 — the bootable disk image.
#
# Starts from the per-arch base image, which already contains the finished
# rootfs, and turns it into a GPT disk with an ESP, two root slots and a data
# partition. Nothing is mounted: see image/scripts/build-image.sh for why that
# matters and how it is avoided.
#
# Build via ./scripts/build.sh image --arch <arch>

ARG BASE_IMAGE=jinx/base-arm64:dev

FROM ${BASE_IMAGE} AS image

ARG JINX_ARCH=arm64
ENV JINX_ARCH=${JINX_ARCH}

# 1 for one without the preset account.
ARG JINX_FOR_PEOPLE=0
ENV JINX_FOR_PEOPLE=${JINX_FOR_PEOPLE}

COPY image/scripts/build-image.sh image/scripts/no-preset.sh /usr/local/lib/jinx/scripts/

# The intermediate partition images are a gigabyte of scratch that has no
# business in a layer; only $JINX_OUT is kept.
RUN --mount=type=cache,target=/build,sharing=locked \
    chmod +x /usr/local/lib/jinx/scripts/build-image.sh \
 && /usr/local/lib/jinx/scripts/build-image.sh "${JINX_ARCH}"

# ---------------------------------------------------------------------------
# Acceptance gate for the image's structure. The real exit criterion is a boot,
# which lives in scripts/run-vm.sh — this catches the failures that would make
# that boot silent.
# ---------------------------------------------------------------------------
FROM image AS image-verify

COPY image/scripts/image-sanity.sh /usr/local/lib/jinx/scripts/
RUN chmod +x /usr/local/lib/jinx/scripts/image-sanity.sh \
 && /usr/local/lib/jinx/scripts/image-sanity.sh "${JINX_ARCH}"

# ---------------------------------------------------------------------------
# What `--output type=local` extracts to the host: the image and its digest,
# and nothing else.
# ---------------------------------------------------------------------------
FROM scratch AS image-export
COPY --from=image /out/ /
