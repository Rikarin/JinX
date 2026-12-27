# syntax=docker/dockerfile:1.10
#
# Stage 0 — the JinX build container.
#
# This is the *only* thing that must exist on the host: no compilers, no SDKs, no
# cross-toolchains. The container is always built for the host's native
# architecture; targeting aarch64 and x86_64 is done by cross-compiling from
# inside it (running foreign containers under emulation is 10-20x slower).
#
# Build it with:  ./scripts/build.sh host-tools

ARG DEBIAN_TAG=trixie-slim

FROM debian:${DEBIAN_TAG} AS host-tools

SHELL ["/bin/bash", "-euo", "pipefail", "-c"]
ENV DEBIAN_FRONTEND=noninteractive
ENV LANG=C.UTF-8
ENV LC_ALL=C.UTF-8

# ---------------------------------------------------------------------------
# Host packages.
#
# Deliberately grouped by why they are here, because this list will be audited
# often: anything that creeps in and ends up *linked into* a target binary is a
# reproducibility bug.
# ---------------------------------------------------------------------------
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked \
    --mount=type=cache,target=/var/lib/apt/lists,sharing=locked \
    rm -f /etc/apt/apt.conf.d/docker-clean \
 && echo 'Binary::apt::APT::Keep-Downloaded-Packages "true";' > /etc/apt/apt.conf.d/keep-cache \
 && apt-get update \
 && apt-get install -y --no-install-recommends \
      `# host compilers: build LLVM, and the mini-GCC that builds glibc` \
      build-essential gcc g++ binutils make patch \
      `# autotools/meson/cmake — the union of what the base recipes need` \
      autoconf automake libtool pkg-config cmake ninja-build meson \
      bison flex gawk gettext m4 gperf texinfo help2man \
      `# gtk-doc.m4 only: some release tarballs (kmod) ship inconsistent` \
      `# autotools output and must be regenerated, and aclocal then needs the` \
      `# macros the project declares even though no documentation is built.` \
      gtk-doc-tools \
      `# scripting used by kernel/systemd/llvm build systems. The last three` \
      `# are Mesa's: it generates dispatch tables and driver descriptors from` \
      `# mako templates, reads a registry with yaml, and compares versions` \
      `# with packaging now that Python 3.12 has dropped distutils. Mesa's` \
      `# check for all three reports "Python >= 3.10 not found", which is` \
      `# true of none of them — hence naming them here.` \
      python3 python3-setuptools python3-jinja2 python3-pyelftools \
      python3-mako python3-yaml python3-packaging perl \
      `# fetch + unpack pinned sources` \
      curl ca-certificates git xz-utils bzip2 zstd unzip rsync file cpio bc jq \
      `# host -dev libs used while *building* tools, never shipped to the target` \
      libssl-dev libelf-dev zlib1g-dev libxml2-dev libncurses-dev \
      `# kernel BTF + module tooling` \
      dwarves kmod \
      `# run foreign test binaries in-container (Phase 1 sanity suite)` \
      qemu-user-static \
      `# image assembly (Phase 2 onwards). btrfs-progs is here for the same` \
      `# reason e2fsprogs is: /data is Btrfs (trinix2 docs/plan/10 § Rewind) and the` \
      `# image is populated with mkfs.btrfs --rootdir --subvol, which is what` \
      `# lets a subvolume layout be built without a loop device. ⚠ Debian's` \
      `# copy is not the one that ships — base/recipes/btrfs-progs is — so the` \
      `# on-disk features the two produce are pinned explicitly in` \
      `# image/scripts/build-image.sh rather than left to either default.` \
      fakeroot gdisk parted dosfstools e2fsprogs btrfs-progs mtools \
      squashfs-tools erofs-utils cryptsetup-bin \
 && rm -rf /var/log/apt

# ---------------------------------------------------------------------------
# JinX layout inside the container.
# ---------------------------------------------------------------------------
ENV JINX_SOURCES=/sources
ENV JINX_TOOLCHAIN=/opt/jinx/toolchain
ENV JINX_SYSROOTS=/opt/jinx/sysroots
ENV JINX_BUILD=/build
ENV JINX_OUT=/out
ENV JINX_SOURCES_MANIFEST=/usr/local/share/jinx/sources.json
ENV PATH=/opt/jinx/toolchain/bin:$PATH

RUN mkdir -p "$JINX_SOURCES" "$JINX_TOOLCHAIN" "$JINX_SYSROOTS" \
             "$JINX_BUILD" "$JINX_OUT" /usr/local/share/jinx /work

COPY docker/scripts/jinx-fetch docker/scripts/jinx-extract docker/scripts/jinx-versions /usr/local/bin/
RUN chmod +x /usr/local/bin/jinx-fetch /usr/local/bin/jinx-extract /usr/local/bin/jinx-versions

# The pinned-source manifest is copied last: bumping a version invalidates only
# this layer, not the whole apt install above.
COPY base/sources.json ${JINX_SOURCES_MANIFEST}

# CMake toolchain files and meson cross files: together they make
# `clang --target=<triple> --sysroot=...` the uniform way every base recipe is
# built, whatever build system upstream happens to use.
COPY toolchain/cmake /usr/local/share/jinx/cmake
COPY toolchain/meson /usr/local/share/jinx/meson

WORKDIR /work
CMD ["/usr/local/bin/jinx-versions"]

# ---------------------------------------------------------------------------
# Phase 0 acceptance gate: the image must be able to cross-build for both
# target architectures. Built as a stage so `docker buildx build --target
# host-tools-verify` fails the build rather than merely printing a warning.
# ---------------------------------------------------------------------------
FROM host-tools AS host-tools-verify
RUN jinx-versions
