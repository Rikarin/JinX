# syntax=docker/dockerfile:1.10
#
# Builds src/compositor and src/shell against Debian's libraries and tests
# them, without
# the toolchain or the image. That it builds is that the test passed.
#
# Build it with:  ./scripts/test-compositor.sh

FROM debian:trixie-slim

SHELL ["/bin/bash", "-euo", "pipefail", "-c"]
ENV LC_ALL=C.UTF-8 JINX_SOURCES=/sources JINX_SOURCES_MANIFEST=/usr/local/share/jinx/sources.json

RUN apt-get update -qq \
 && apt-get install -y -qq --no-install-recommends \
      clang lld libc6-dev meson ninja-build pkg-config perl python3 curl ca-certificates \
      `# what wlroots needs` \
      libwayland-dev wayland-protocols libdrm-dev libpixman-1-dev libxkbcommon-dev \
      libinput-dev libseat-dev libudev-dev libdisplay-info-dev hwdata xkb-data \
      `# the clients of the test` \
      foot foot-terminfo fonts-dejavu-core grim wtype \
 && rm -rf /var/lib/apt/lists/*

COPY docker/scripts/jinx-fetch /usr/local/bin/
COPY base/sources.json ${JINX_SOURCES_MANIFEST}

# As base/recipes/wlroots configures it. Without a libdir, meson takes
# /usr/lib64 on x86_64, where Debian's pkg-config and loader do not look.
RUN archive=$(jinx-fetch wlroots) \
 && mkdir /tmp/wlroots && tar xf "$archive" -C /tmp/wlroots --strip-components=1 \
 && CC=clang meson setup /tmp/build /tmp/wlroots --prefix=/usr --libdir=lib --buildtype=release \
      -Dwerror=false -Drenderers=[] -Dallocators=[] -Dbackends=drm,libinput -Dsession=enabled \
      -Dxwayland=disabled -Dexamples=false -Dcolor-management=disabled \
      -Dlibliftoff=disabled -Dxcb-errors=disabled \
 && ninja -C /tmp/build install && ldconfig && rm -rf /tmp/build /tmp/wlroots "$archive"

RUN case $(uname -m) in aarch64) pin=sable-arm64 ;; *) pin=sable-x86_64 ;; esac \
 && archive=$(jinx-fetch "$pin") \
 && mkdir /opt/sable && tar xf "$archive" -C /opt/sable --strip-components=1 && rm "$archive"
ENV PATH=/opt/sable:$PATH

COPY base/recipes/jinx-protocols/protocol /protocol
COPY base/recipes/jinx-wl-demo/src/demo.c /demo.c
COPY src /work
RUN /work/compositor/tests/run.sh /protocol /demo.c

# Platform where Sable keeps what it fetched from git, as jinx_sable_packages in
# base/scripts/build-base.sh puts it.
RUN url=https://github.com/SableLang/Platform \
 && dir=~/.sable/cache/git/checkouts/Platform-$(printf '%s' $url | sha256sum | cut -c1-16)/$(jinx-fetch --version platform) \
 && archive=$(jinx-fetch platform) \
 && mkdir -p "$dir" && tar xf "$archive" -C "$dir" --strip-components=1 && rm "$archive"
RUN cd /work/wallpaper && sable fmt --check && sable test --doc
RUN cd /work/shell && sable fmt --check && sable build --release --locked --offline \
 && for _ in 1 2 3; do tests/shell.sh /work/compositor/target/release/jinx-compositor target/release/jinx-shell /work/wallpaper/pictures; done
