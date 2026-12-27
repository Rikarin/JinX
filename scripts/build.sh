#!/usr/bin/env bash
# Builds JinX, in Docker. Nothing is compiled on the host.
#
#   scripts/build.sh <stage>... [--arch arm64|x86_64|all] [--verify]
#                    [--with-lavapipe] [--progress plain|auto] [--no-cache]
#
# Stages, in order:
#   host-tools   the build container
#   toolchain    the compiler, and one architecture's sysroot
#   base         the base system's packages, cross-built into a root filesystem
#   image        out/jinx-<arch>.img
#   all          every one of them
#
# A stage builds on the last image of the stage before it and does not notice
# when that is older than its inputs: after a change to an early stage, name
# the later ones too.
#
# --with-lavapipe puts a software Vulkan driver and a program that tries it in
# the image, for running applications that need Vulkan where there is no GPU. It
# compiles LLVM, which takes long.
#
# Runs under macOS's bash 3.2 as well.
set -euo pipefail

cd "$(dirname "$0")/.."

die() { printf 'build.sh: %s\n' "$*" >&2; exit 1; }
usage() { sed -n '2,/^set -/{/^#/p;}' "$0" | sed 's/^# \{0,1\}//'; }

case "$(uname -m)" in
    arm64|aarch64) arches=arm64 ;;
    *)             arches=x86_64 ;;
esac
stages=''
verify=0
with=''
progress=auto
extra=()

while [ $# -gt 0 ]; do
    case "$1" in
        host-tools|toolchain|base|image) stages="$stages $1" ;;
        all)         stages='host-tools toolchain base image' ;;
        --arch)      [ $# -gt 1 ] || die '--arch needs a value'; arches="$2"; shift ;;
        --verify)    verify=1 ;;
        --with-lavapipe) with='jinx-vk-probe' ;;
        --progress)  [ $# -gt 1 ] || die '--progress needs a value'; progress="$2"; shift ;;
        --no-cache)  extra+=(--no-cache) ;;
        -h|--help)   usage; exit 0 ;;
        *)           die "unknown argument '$1' (see --help)" ;;
    esac
    shift
done

[ -n "$stages" ] || { usage; exit 1; }
[ "$arches" != all ] || arches='arm64 x86_64'
for arch in $arches; do
    case "$arch" in arm64|x86_64) ;; *) die "unknown architecture '$arch'" ;; esac
done
docker buildx version >/dev/null 2>&1 || die 'docker with buildx is needed, and running'

mkdir -p .cache/sources out

# build <dockerfile> <target> <tag, or empty> [docker arguments...]
build() {
    local file="$1" target="$2" tag="$3"
    shift 3
    printf '==> %s\n' "$target${tag:+ ($tag)}"
    docker buildx build \
        --file "docker/$file.Dockerfile" \
        --target "$target" \
        --build-context sources=.cache/sources \
        --progress "$progress" \
        ${extra[@]+"${extra[@]}"} \
        ${tag:+--tag "$tag" --load} \
        "$@" .
}

# staged <dockerfile> <target> <tag> [docker arguments...]
staged() {
    build "$@"
    if [ "$verify" -eq 1 ]; then
        local file="$1" target="$2"
        shift 3
        build "$file" "$target-verify" '' "$@"
    fi
}

for stage in host-tools toolchain base image; do
    case " $stages " in *" $stage "*) ;; *) continue ;; esac

    if [ "$stage" = host-tools ]; then
        staged host-tools host-tools jinx/host-tools:dev
        continue
    fi

    for arch in $arches; do
        case "$stage" in
            toolchain)
                staged toolchain toolchain "jinx/toolchain-$arch:dev" \
                    --build-arg HOST_TOOLS_IMAGE=jinx/host-tools:dev \
                    --build-arg "JINX_ARCH=$arch" ;;
            base)
                staged base base "jinx/base-$arch:dev" \
                    --build-arg "TOOLCHAIN_IMAGE=jinx/toolchain-$arch:dev" \
                    --build-arg "JINX_WITH=$with" \
                    --build-arg "JINX_ARCH=$arch" ;;
            image)
                staged image image "jinx/image-$arch:dev" \
                    --build-arg "BASE_IMAGE=jinx/base-$arch:dev" \
                    --build-arg "JINX_ARCH=$arch"
                build image image-export '' \
                    --build-arg "BASE_IMAGE=jinx/base-$arch:dev" \
                    --build-arg "JINX_ARCH=$arch" \
                    --output type=local,dest=out ;;
        esac
    done
done
