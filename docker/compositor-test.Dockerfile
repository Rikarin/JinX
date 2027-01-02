# syntax=docker/dockerfile:1.10
#
# Builds src/Compositor, src/Settings and src/Shell against Debian's libraries and tests
# them, without
# the toolchain or the image. That it builds does not say that a test passed: each is
# tried, whatever the others did, and `jinx-try --report` in it lists what failed.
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
      `# and what draws as a GPU would` \
      libegl-dev libgles-dev libgbm-dev libegl-mesa0 libgl1-mesa-dri \
      `# the clients of the test` \
      foot foot-terminfo fonts-dejavu-core grim wtype unzip \
      `# another toolkit, to copy and paste with` \
      python3-gi gir1.2-gtk-4.0 \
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
      -Dwerror=false -Drenderers=gles2 -Dallocators=gbm -Dbackends=drm,libinput -Dsession=enabled \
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
COPY src /work
COPY docker/scripts/jinx-try /usr/local/bin/
RUN jinx-try Compositor 'tests/run.sh /protocol'

# Platform, Anbu, Clients and PDF, which goes by an Anbu of its own, where Sable keeps what it fetched from git, as
# jinx_sable_packages in base/scripts/build-base.sh puts them.
RUN for pin in platform=Platform anbu=Anbu clients=Clients pdf=PDF anbu-pdf=Anbu; do \
      name=${pin#*=} pin=${pin%=*}; url=https://github.com/SableLang/$name; \
      dir=~/.sable/cache/git/checkouts/$name-$(printf '%s' $url | sha256sum | cut -c1-16)/$(jinx-fetch --version $pin); \
      archive=$(jinx-fetch $pin); \
      mkdir -p "$dir"; tar xf "$archive" -C "$dir" --strip-components=1; rm "$archive"; \
    done
RUN jinx-try Splash 'sable fmt --check' 'sable test --offline'
RUN jinx-try Wallpaper 'sable fmt --check' 'sable test --doc'
RUN jinx-try Wire 'sable fmt --check' && jinx-try Theme 'sable fmt --check' && jinx-try TopBar 'sable fmt --check' 'sable test --locked --offline'
RUN jinx-try Dock 'sable fmt --check' 'sable test --locked --offline'
RUN jinx-try Desktop 'sable fmt --check' 'sable test --locked --offline'
RUN jinx-try JinX 'sable fmt --check' 'sable test --locked --offline' './api.sh'
RUN jinx-try Hello 'sable fmt --check' 'sable test --locked --offline'
RUN jinx-try CalculatorEngine 'sable fmt --check' 'sable test --locked --offline'
RUN jinx-try Calculator 'sable fmt --check' 'sable test --locked --offline'
RUN jinx-try ChessEngine 'sable fmt --check' 'sable test --locked --offline'
RUN jinx-try Glance 'sable fmt --check' 'sable test --locked --offline' 'sable build --release --locked --offline'
RUN jinx-try ChessPreview 'sable fmt --check' 'sable test --locked --offline'
RUN jinx-try Chess 'sable fmt --check' 'sable test --locked --offline'
RUN jinx-try Readings 'sable fmt --check' 'sable test --locked --offline'
RUN jinx-try ActivityMonitor 'sable fmt --check' 'sable test --locked --offline'
RUN jinx-try Console 'sable fmt --check' 'sable test --locked --offline'
RUN jinx-try Terminal 'sable fmt --check' 'sable test --locked --offline' \
      'sable build --locked --offline && tests/menu.sh /work/Compositor/target/release/jinx-compositor target/dev/jinx-terminal /work/Compositor/target/release/compositor-test-client'
RUN jinx-try SystemSettings 'sable fmt --check' 'sable test --locked --offline'
RUN jinx-try Meters 'sable fmt --check' 'sable test --locked --offline'
RUN jinx-try BundleTool 'sable fmt --check' 'sable test --locked --offline' 'sable build --release --locked --offline && tests/tool.sh target/release'
RUN jinx-try Bundle 'sable fmt --check' 'sable test --locked --offline' 'sable build --release --locked --offline && tests/open.sh target/release /work/BundleTool/target/release'
RUN jinx-try Spaces 'sable fmt --check' 'sable test --locked --offline'
RUN jinx-try Folders 'sable fmt --check' 'sable test --locked --offline'
RUN jinx-try FileWork 'sable fmt --check' 'sable test --locked --offline'
RUN jinx-try WorkProgress 'sable fmt --check' 'sable test --locked --offline'
RUN jinx-try GlancePanel 'sable fmt --check' 'sable test --locked --offline'
RUN jinx-try SearchPanel 'sable fmt --check' 'sable test --locked --offline'
RUN jinx-try Files 'sable fmt --check' 'sable test --locked --offline'
RUN jinx-try TextEdit 'sable fmt --check' 'sable test --locked --offline'
RUN jinx-try Scanner 'sable fmt --check' 'sable test --locked --offline'
RUN jinx-try Picker 'sable fmt --check' 'sable test --locked --offline' 'sable build --release --locked --offline'
RUN jinx-try DBus 'sable fmt --check' 'sable test --locked --offline'
RUN jinx-try DBusTesting 'sable fmt --check' 'sable test --locked --offline'
# Their other tests need more of the kernel: scripts/test-compositor.sh.
RUN jinx-try Sandbox 'sable fmt --check' 'sable test --locked --offline' 'sable build --release --locked --offline'
RUN jinx-try Gate 'sable fmt --check' 'sable test --locked --offline' 'sable build --release --locked --offline'
RUN jinx-try ServiceHost 'sable fmt --check' 'sable test --locked --offline'
RUN jinx-try GlanceService 'sable fmt --check' 'sable test --locked --offline' 'sable build --release --locked --offline'
RUN jinx-try Beacon 'sable fmt --check' 'sable test --locked --offline' 'sable build --release --locked --offline'
RUN jinx-try Services 'sable fmt --check' && jinx-try SystemInfo 'sable fmt --check' 'sable test --locked --offline'
RUN jinx-try PowerMode 'sable fmt --check' 'sable test --locked --offline' 'sable build --locked --offline'
RUN jinx-try DeviceLink 'sable fmt --check' 'sable test --locked --offline'
RUN jinx-try Accounts 'sable fmt --check' 'sable test --locked --offline'
RUN jinx-try Approval 'sable fmt --check' && jinx-try Approvals 'sable fmt --check' 'sable test --locked --offline' 'sable build --locked --offline'
RUN jinx-try ApprovalDialog 'sable fmt --check' 'sable test --locked --offline'
RUN jinx-try AsCaller 'sable fmt --check' 'sable build --locked --offline && tests/caller.sh target/dev/jinx-as-caller'
RUN jinx-try Login 'sable fmt --check' 'sable test --locked --offline' 'sable build --locked --offline'
RUN jinx-try LoginPanel 'sable fmt --check' 'sable test --locked --offline'
RUN jinx-try SettingsStore 'sable fmt --check' 'sable test --locked --offline'
RUN jinx-try Settings 'sable fmt --check' 'sable build --release --locked --offline && tests/settings.sh target/release/jinx-settings && tests/pick.sh target/release/jinx-settings && tests/print.sh target/release/jinx-settings'
RUN jinx-try DockLink 'sable fmt --check' 'sable test --locked --offline'
RUN jinx-try ShellLink 'sable fmt --check' 'sable test --locked --offline'
RUN jinx-try Notices 'sable fmt --check' 'sable test --locked --offline'
RUN jinx-try NoticeCenter 'sable fmt --check' 'sable test --locked --offline'
RUN jinx-try Players 'sable fmt --check' 'sable test --locked --offline'
RUN jinx-try ControlCenter 'sable fmt --check' 'sable test --locked --offline'
RUN jinx-try CapturePanel 'sable fmt --check' 'sable test --locked --offline'
RUN jinx-try PrintPanel 'sable fmt --check' 'sable test --locked --offline' 'sable build --release --locked --offline'
RUN jinx-try PrintPages 'sable fmt --check' 'sable test --locked --offline' \
      'sable build --release --locked --offline && install -D -t /usr/lib/jinx target/release/jinx-print-pages'
# The sound system itself, with devices that are made up.
RUN apt-get update -qq && apt-get install -y -qq --no-install-recommends gettext libasound2-dev libsndfile1-dev libglib2.0-dev liblua5.4-dev && rm -rf /var/lib/apt/lists/*
COPY docker/scripts/install-sound /usr/local/bin/
COPY base/recipes/pipewire /sound/pipewire
COPY base/recipes/wireplumber /sound/wireplumber
RUN install-sound /sound
RUN jinx-try Sound 'sable fmt --check' 'sable test --locked --offline' \
      'sable build --release --locked --offline && for _ in 1 2 3; do tests/sound.sh target/release/jinx-sound && tests/closed.sh; done'
RUN jinx-try Network 'sable fmt --check' 'sable test --locked --offline' 'sable build --release --locked --offline'
RUN jinx-try Bluetooth 'sable fmt --check' 'sable test --locked --offline' 'sable build --release --locked --offline'
RUN jinx-try Nearby 'sable fmt --check' 'sable test --locked --offline' 'sable build --release --locked --offline'
RUN jinx-try Shell './generate.sh /protocol && sable build --release --locked --offline' 'sable fmt --check package.sb src/*.sb' \
 && for test in shell menus names desktop dock application switch system status approval search overview login lock; do \
      jinx-try Shell "for _ in 1 2 3; do tests/$test.sh /work/Compositor/target/release/jinx-compositor target/release/jinx-shell /work/Wallpaper/pictures /work/Compositor/target/release/compositor-test-client /work/Settings/target/release/jinx-settings; done"; done \
 && jinx-try Shell 'tests/dark.sh /work/Compositor/target/release/jinx-compositor target/release/jinx-shell /work/Wallpaper/pictures /work/Settings/target/release/jinx-settings' \
      'for _ in 1 2 3; do tests/dock-settings.sh /work/Compositor/target/release/jinx-compositor target/release/jinx-shell /work/Wallpaper/pictures /work/Settings/target/release/jinx-settings /work/Compositor/target/release/compositor-test-client; done' \
      'for _ in 1 2 3; do tests/notices.sh /work/Compositor/target/release/jinx-compositor target/release/jinx-shell /work/Wallpaper/pictures /work/Settings/target/release/jinx-settings /work/Compositor/target/release/compositor-test-client; done' \
      'for _ in 1 2 3; do tests/controls.sh /work/Compositor/target/release/jinx-compositor target/release/jinx-shell /work/Wallpaper/pictures /work/Settings/target/release/jinx-settings /work/Compositor/target/release/compositor-test-client; done' \
      'for _ in 1 2 3; do tests/capture.sh /work/Compositor/target/release/jinx-compositor target/release/jinx-shell /work/Wallpaper/pictures /work/Settings/target/release/jinx-settings /work/Compositor/target/release/compositor-test-client; done' \
      'for _ in 1 2 3; do tests/devices.sh /work/Compositor/target/release/jinx-compositor target/release/jinx-shell /work/Wallpaper/pictures /work/Settings/target/release/jinx-settings /work/Compositor/target/release/compositor-test-client; done' \
      'for _ in 1 2 3; do tests/permissions.sh /work/Compositor/target/release/jinx-compositor target/release/jinx-shell /work/Wallpaper/pictures /work/Settings/target/release/jinx-settings /work/Compositor/target/release/compositor-test-client; done' \
      'for _ in 1 2 3; do tests/sound.sh /work/Compositor/target/release/jinx-compositor target/release/jinx-shell /work/Wallpaper/pictures /work/Settings/target/release/jinx-settings /work/Compositor/target/release/compositor-test-client /work/Sound/target/release/jinx-sound; done' \
      'for _ in 1 2 3; do tests/wifi.sh /work/Compositor/target/release/jinx-compositor target/release/jinx-shell /work/Wallpaper/pictures /work/Settings/target/release/jinx-settings /work/Compositor/target/release/compositor-test-client /work/Network/target/release/jinx-network; done' \
      'for _ in 1 2 3; do tests/bluetooth.sh /work/Compositor/target/release/jinx-compositor target/release/jinx-shell /work/Wallpaper/pictures /work/Settings/target/release/jinx-settings /work/Compositor/target/release/compositor-test-client /work/Bluetooth/target/release/jinx-bluetooth; done' \
      '(cd ../TextEdit && sable build --release --locked --offline) && for _ in 1 2 3; do tests/print.sh /work/Compositor/target/release/jinx-compositor target/release/jinx-shell /work/Wallpaper/pictures /work/Settings/target/release/jinx-settings /work/TextEdit/target/release/jinx-text-edit /work/PrintPanel/target/release/jinx-print-panel; done' \
      '(cd ../Scanner && sable build --release --locked --offline) && for _ in 1 2 3; do tests/scan.sh /work/Compositor/target/release/jinx-compositor target/release/jinx-shell /work/Wallpaper/pictures /work/Scanner/target/release/jinx-scanner; done' \
      'for _ in 1 2 3; do tests/others.sh /work/Compositor/target/release/jinx-compositor /work/Settings/target/release/jinx-settings /work/Picker/target/release/jinx-picker; done'
# After all that has a window: with a driver for Vulkan those would draw by it.
RUN apt-get update -qq && apt-get install -y -qq --no-install-recommends libvulkan1 mesa-vulkan-drivers && rm -rf /var/lib/apt/lists/* \
 && jinx-try VulkanProbe 'sable fmt --check' \
      'sable build --locked --offline && tests/probe.sh /work/Compositor/target/release/jinx-compositor target/dev/jinx-vk-probe'
# The network as it is, and what is at the other end of the cable. Its test needs more
# of the kernel: scripts/test-compositor.sh.
RUN apt-get update -qq && apt-get install -y -qq --no-install-recommends \
      systemd polkitd nftables iproute2 iputils-ping dnsmasq-base ncat wireguard-tools \
      `# and what finds others on it` \
      avahi-daemon libnss-mdns libnss-myhostname procps && rm -rf /var/lib/apt/lists/*
# What prints, with a printer that is made up. Its test needs as much.
RUN apt-get update -qq && apt-get install -y -qq --no-install-recommends \
      llvm make libavahi-client-dev libssl-dev libsystemd-dev zlib1g-dev cups-daemon cups-client cups-filters && rm -rf /var/lib/apt/lists/*
COPY docker/scripts/install-cups /usr/local/bin/
COPY base/recipes/cups /cups
RUN install-cups /cups
RUN jinx-try Printing 'sable fmt --check' 'sable test --locked --offline' 'sable build --release --locked --offline'
# What makes and checks the file systems of sticks, and a computer that shares a folder. Its
# test mounts them: scripts/test-compositor.sh.
RUN apt-get update -qq && apt-get install -y -qq --no-install-recommends \
      dosfstools exfatprogs e2fsprogs btrfs-progs ntfs-3g erofs-utils samba && rm -rf /var/lib/apt/lists/*
RUN jinx-try Disks 'sable fmt --check' 'sable test --locked --offline' 'sable build --release --locked --offline'
RUN jinx-try Installer 'sable fmt --check' 'sable build --release --locked --offline'
# With the checks of all recipes, which are written there. Last, since any change
# to a recipe has it run again.
COPY base/recipes /recipes
RUN mkdir /promises && for file in /recipes/*/promises.json; do name=${file%/*}; cp "$file" "/promises/${name##*/}.json"; done \
 && jinx-try Conformance 'sable fmt --check' 'sable test --locked --offline' \
      'sable build --release --locked --offline && target/release/jinx-conformance --list /promises'
