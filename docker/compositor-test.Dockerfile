# syntax=docker/dockerfile:1.10
#
# Builds src/Compositor, src/Settings and src/Shell against Debian's libraries and tests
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
      foot foot-terminfo fonts-dejavu-core grim wtype unzip \
      `# the settings, and a bus for their test` \
      libdbus-1-dev dbus-daemon dbus-bin libsqlite3-dev \
      `# what checks a password` \
      libcrypt-dev libpam0g-dev \
      `# what makes the image of an application` \
      erofs-utils \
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

# The typeface of the image, by which the names in the bar have their places.
RUN archive=$(jinx-fetch inter) && dir=/usr/share/fonts/truetype/inter && mkdir -p "$dir" \
 && unzip -qj "$archive" 'extras/ttf/Inter-Regular.ttf' 'extras/ttf/Inter-Medium.ttf' 'extras/ttf/Inter-Bold.ttf' -d "$dir" && rm "$archive"

COPY base/recipes/jinx-protocols/protocol /protocol
COPY base/recipes/jinx-wl-demo/src/demo.c /demo.c
COPY src /work
RUN /work/Compositor/tests/run.sh /protocol /demo.c

# Platform, Anbu and Clients where Sable keeps what it fetched from git, as
# jinx_sable_packages in base/scripts/build-base.sh puts them.
RUN for name in Platform Anbu Clients; do \
      url=https://github.com/SableLang/$name pin=${name,}; \
      dir=~/.sable/cache/git/checkouts/$name-$(printf '%s' $url | sha256sum | cut -c1-16)/$(jinx-fetch --version $pin); \
      archive=$(jinx-fetch $pin); \
      mkdir -p "$dir"; tar xf "$archive" -C "$dir" --strip-components=1; rm "$archive"; \
    done
RUN cd /work/Splash && sable fmt --check && sable test --offline
RUN cd /work/Wallpaper && sable fmt --check && sable test --doc
RUN cd /work/Wire && sable fmt --check && cd ../Theme && sable fmt --check && cd ../TopBar && sable fmt --check && sable test --locked --offline
RUN cd /work/Dock && sable fmt --check && sable test --locked --offline
RUN cd /work/Desktop && sable fmt --check && sable test --locked --offline
RUN cd /work/JinX && sable fmt --check && sable test --locked --offline && ./api.sh
RUN cd /work/Hello && sable fmt --check && sable test --locked --offline
RUN cd /work/CalculatorEngine && sable fmt --check && sable test --locked --offline
RUN cd /work/Calculator && sable fmt --check && sable test --locked --offline
RUN cd /work/ChessEngine && sable fmt --check && sable test --locked --offline
RUN cd /work/Chess && sable fmt --check && sable test --locked --offline
RUN cd /work/Readings && sable fmt --check && sable test --locked --offline
RUN cd /work/ActivityMonitor && sable fmt --check && sable test --locked --offline
RUN cd /work/Console && sable fmt --check && sable test --locked --offline
RUN cd /work/Terminal && sable fmt --check && sable test --locked --offline
RUN cd /work/SystemSettings && sable fmt --check && sable test --locked --offline
RUN cd /work/Meters && sable fmt --check && sable test --locked --offline
RUN cd /work/BundleTool && sable fmt --check && sable test --locked --offline && sable build --release --locked --offline && tests/tool.sh target/release
RUN cd /work/Bundle && sable fmt --check && sable test --locked --offline && sable build --release --locked --offline && tests/open.sh target/release /work/BundleTool/target/release
RUN cd /work/Folders && sable fmt --check && sable test --locked --offline
RUN cd /work/FileWork && sable fmt --check && sable test --locked --offline
RUN cd /work/WorkProgress && sable fmt --check && sable test --locked --offline
RUN cd /work/Files && sable fmt --check && sable test --locked --offline
RUN cd /work/TextEdit && sable fmt --check && sable test --locked --offline
RUN cd /work/Picker && sable fmt --check && sable test --locked --offline
RUN cd /work/DBus && sable fmt --check && sable test --locked --offline
RUN cd /work/DBusTesting && sable fmt --check && sable test --locked --offline
# Their other tests need more of the kernel: scripts/test-compositor.sh.
RUN cd /work/Sandbox && sable fmt --check && sable test --locked --offline && sable build --release --locked --offline
RUN cd /work/Gate && sable fmt --check && sable test --locked --offline && sable build --release --locked --offline
RUN cd /work/ServiceHost && sable fmt --check && sable test --locked --offline
RUN cd /work/Services && sable fmt --check && cd ../SystemInfo && sable fmt --check && sable test --locked --offline
RUN cd /work/Accounts && sable fmt --check && sable test --locked --offline
RUN cd /work/Approval && sable fmt --check && cd ../Approvals && sable fmt --check && sable test --locked --offline && sable build --locked --offline
RUN cd /work/ApprovalDialog && sable fmt --check && sable test --locked --offline
RUN cd /work/SettingsStore && sable fmt --check && sable test --locked --offline
RUN cd /work/Settings && sable fmt --check && sable build --release --locked --offline && tests/settings.sh target/release/jinx-settings && tests/pick.sh target/release/jinx-settings
RUN cd /work/Shell && ./generate.sh /protocol && sable fmt --check package.sb src/*.sb && sable build --release --locked --offline \
 && for _ in 1 2 3; do for test in shell menus desktop dock application switch system status approval; do \
      tests/$test.sh /work/Compositor/target/release/jinx-compositor target/release/jinx-shell /work/Wallpaper/pictures /work/Compositor/target/release/compositor-test-client || exit 1; done; done \
 && tests/dark.sh /work/Compositor/target/release/jinx-compositor target/release/jinx-shell /work/Wallpaper/pictures /work/Settings/target/release/jinx-settings
# With the checks of all recipes, which are written there. Last, since any change
# to a recipe has it run again.
COPY base/recipes /recipes
RUN cd /work/Conformance && sable fmt --check && sable test --locked --offline && sable build --release --locked --offline \
 && mkdir /promises && for file in /recipes/*/promises.json; do name=${file%/*}; cp "$file" "/promises/${name##*/}.json"; done \
 && target/release/jinx-conformance --list /promises
