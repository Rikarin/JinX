#!/usr/bin/env bash
# Builds JinX, in Docker. Nothing is compiled on the host.
#
#   scripts/build.sh <stage>... [--arch arm64|x86_64|all] [--verify]
#                    [--with-lavapipe] [--for-people] [--signing <folder>]
#                    [--progress plain|auto] [--no-cache]
#
# Stages, in order:
#   host-tools   the build container
#   toolchain    the compiler, and one architecture's sysroot
#   base         the base system's packages, cross-built into a root filesystem
#   image        out/jinx-<arch>.img
#   all          every one of them
#
# A stage builds on the last image of the stage before it. Where that is not
# there, or was made of something else than what is here now, the build stops
# before it starts and says which stages to name. It does as well with less than
# 30 GB free, which a full disk in the middle of it costs hours to find out.
#
# --with-lavapipe puts a software Vulkan driver and a program that tries it in
# the image, for running applications that need Vulkan where there is no GPU. It
# compiles LLVM, which takes long.
#
# --for-people leaves the account `jinx` and the password of root out of the image:
# the login window asks for the first account. The checks that boot an image log in
# as these, so they are for one without this.
#
# --signing has the image's applications signed by who is in the folder: root.pem,
# developer.pem and developer.key, as `jinx-bundle identity` makes them. Without it
# each image makes an authority of its own and forgets its keys. With it and
# SOURCE_DATE_EPOCH two builds have the same signatures to the last byte.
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
people=0
signing=''
progress=auto
extra=()

while [ $# -gt 0 ]; do
    case "$1" in
        host-tools|toolchain|base|image) stages="$stages $1" ;;
        all)         stages='host-tools toolchain base image' ;;
        --arch)      [ $# -gt 1 ] || die '--arch needs a value'; arches="$2"; shift ;;
        --verify)    verify=1 ;;
        --with-lavapipe) with='jinx-vk-probe' ;;
        --for-people) people=1 ;;
        --signing)   [ $# -gt 1 ] || die '--signing needs a folder'; signing="$2"; shift ;;
        --progress)  [ $# -gt 1 ] || die '--progress needs a value'; progress="$2"; shift ;;
        --no-cache)  extra+=(--no-cache) ;;
        -h|--help)   usage; exit 0 ;;
        *)           die "unknown argument '$1' (see --help)" ;;
    esac
    shift
done

[ -n "$stages" ] || { usage; exit 1; }
if [ -n "$signing" ]; then
    for file in root.pem developer.pem developer.key; do
        [ -s "$signing/$file" ] || die "--signing: $signing has no $file"
    done
fi
[ "$arches" != all ] || arches='arm64 x86_64'
for arch in $arches; do
    case "$arch" in arm64|x86_64) ;; *) die "unknown architecture '$arch'" ;; esac
done
docker buildx version >/dev/null 2>&1 || die 'docker with buildx is needed, and running'

mkdir -p .cache/sources out

# --- What a stage is made of --------------------------------------------------

# <path>...: a hash of the files there, as git sees them: not what is built.
files() {
    local list
    list="$(git -c core.quotePath=false ls-files -co --exclude-standard -- "$@" | LC_ALL=C sort -u \
        | while IFS= read -r file; do [ ! -f "$file" ] || printf '%s\n' "$file"; done)"
    { printf '%s\n' "$list"; printf '%s\n' "$list" | git hash-object --stdin-paths; } | git hash-object --stdin
}

# The pins that the toolchain's scripts name, as they are in base/sources.json:
# the bump of another leaves the toolchain as it is.
toolchain_pins() {
    grep -hv '^ *#' toolchain/scripts/* | awk '
        NR == FNR { gsub(/[^A-Za-z0-9_.+-]+/, " "); for (at = 1; at <= NF; at++) named[$at] = 1; next }
        /^    "[^"]+": \{/ { split($0, part, "\""); on = (part[2] in named) || part[2] ~ /^llvm-/ }
        on { print }
        /^    \}/ { on = 0 }' - base/sources.json
}

# <stage>: a hash of all it is made of, the stages before it among that.
inputs() {
    case "$1" in
        host-tools) files docker/host-tools.Dockerfile docker/scripts toolchain/cmake toolchain/meson ;;
        toolchain)  { inputs host-tools; files docker/toolchain.Dockerfile toolchain/scripts; toolchain_pins; } | git hash-object --stdin ;;
        base)       { inputs toolchain; files docker/base.Dockerfile base src; } | git hash-object --stdin ;;
        image)      { inputs base; files docker/image.Dockerfile image; } | git hash-object --stdin ;;
    esac
}

# <arch>: stops where a stage that is needed and not built now is stale.
check_stages() {
    local arch="$1" stage tag made last='' first='' why='' rest=''
    for stage in host-tools toolchain base image; do
        case " $stages " in *" $stage "*) last="$stage" ;; esac
    done
    for stage in host-tools toolchain base image; do
        [ "$stage" != "$last" ] || break
        if [ -z "$first" ]; then
            # One that is built now is right, and so is what is before it only
            # if it was checked, which it is by now.
            case " $stages " in *" $stage "*) continue ;; esac
            tag="jinx/$stage-$arch:dev"
            [ "$stage" != host-tools ] || tag="jinx/host-tools:dev"
            made="$(docker image inspect --format '{{index .Config.Labels "jinx.inputs"}}' "$tag" 2>/dev/null)" || made=none
            [ "$made" != "$(inputs "$stage")" ] || continue
            first="$stage"
            why="was made of something else than what is here now"
            [ "$made" != none ] || why='is not there'
        fi
        rest="$rest $stage"
    done
    [ -z "$first" ] || die "the $first stage $why ($tag). Build it, and what is after it, too:
    scripts/build.sh$rest $last --arch $arch"
}

# Where the build's files go, and Docker's where they are on this machine and
# not in a virtual one's disk, whose own limit is not seen from here.
check_disk() {
    local least=30 folder free
    for folder in . "$(docker info --format '{{.DockerRootDir}}' 2>/dev/null || true)"; do
        [ -d "$folder" ] || continue
        free="$(df -Pk "$folder" | awk 'NR == 2 { print int($4 / 1000 / 1000 * 1.024) }')"
        [ "$free" -ge "$least" ] || die "only $free GB are free where $folder is, and a build may need $least. Make room first."
    done
}

if [ "$stages" != ' host-tools' ]; then check_disk; fi
for arch in $arches; do check_stages "$arch"; done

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
    local file="$1" target="$2" tag="$3" made
    shift 3
    # From before it starts: what is changed meanwhile may not be in it.
    made="$(inputs "$target")"
    build "$file" "$target" "$tag" --label "jinx.inputs=$made" "$@"
    if [ "$verify" -eq 1 ]; then
        build "$file" "$target-verify" '' "$@"
    fi
}

# Who signs reaches the base as secrets, and by its public half another signer is
# another build.
signed=()
if [ -n "$signing" ]; then
    signed+=(--secret "id=jinx-signing-root,src=$signing/root.pem"
             --secret "id=jinx-signing-certificate,src=$signing/developer.pem"
             --secret "id=jinx-signing-key,src=$signing/developer.key"
             --build-arg "JINX_SIGNER=$(cat "$signing/root.pem" "$signing/developer.pem" | git hash-object --stdin)")
fi
[ -z "${SOURCE_DATE_EPOCH:-}" ] || signed+=(--build-arg "SOURCE_DATE_EPOCH=$SOURCE_DATE_EPOCH")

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
                    ${signed[@]+"${signed[@]}"} \
                    --build-arg "JINX_ARCH=$arch" ;;
            image)
                staged image image "jinx/image-$arch:dev" \
                    --build-arg "BASE_IMAGE=jinx/base-$arch:dev" \
                    --build-arg "JINX_FOR_PEOPLE=$people" \
                    --build-arg "JINX_ARCH=$arch"
                build image image-export '' \
                    --build-arg "BASE_IMAGE=jinx/base-$arch:dev" \
                    --build-arg "JINX_FOR_PEOPLE=$people" \
                    --build-arg "JINX_ARCH=$arch" \
                    --output type=local,dest=out ;;
        esac
    done
done
