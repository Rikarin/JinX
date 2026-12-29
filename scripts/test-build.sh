#!/usr/bin/env bash
# scripts/build.sh stops on a stale stage and on a full disk, before it builds.
# With a copy of what the stages are made of, and a docker and a df that only
# say what they are told to: seconds, and nothing is built.
set -euo pipefail

cd "$(dirname "$0")/.."
work="$(mktemp -d)"
trap 'rm -r "$work"' EXIT
mkdir -p "$work/bin" "$work/labels" "$work/repo/src/Hello"
for folder in docker toolchain image base/scripts; do
    mkdir -p "$work/repo/$folder"
    cp -R "$folder/." "$work/repo/$folder"
done
mkdir -p "$work/repo/base/recipes/zlib" "$work/repo/scripts"
cp base/sources.json "$work/repo/base/"
cp scripts/build.sh "$work/repo/scripts/"
echo one > "$work/repo/src/Hello/main.sb"

cat > "$work/bin/docker" <<'STUB'
#!/usr/bin/env bash
# Keeps the label that a build gave to a tag, and says it.
case "$1 $2" in
    'buildx version') ;;
    'info --format') echo /not/here ;;
    'image inspect') cat "$LABELS/${5//\//_}" 2>/dev/null ;;
    'buildx build')
        tag='' label=''
        while [ $# -gt 0 ]; do
            case "$1" in --tag) tag="$2" ;; --label) label="${2#jinx.inputs=}" ;; esac
            shift
        done
        [ -z "$tag" ] || echo "$label" > "$LABELS/${tag//\//_}" ;;
esac
STUB
cat > "$work/bin/df" <<'STUB'
#!/usr/bin/env bash
printf 'Filesystem 1024-blocks Used Available Capacity Mounted on\n/dev/x 1 1 %s 1%% /\n' "$FREE"
STUB
chmod +x "$work/bin/docker" "$work/bin/df"
export PATH="$work/bin:$PATH" LABELS="$work/labels" FREE=90000000
cd "$work/repo"
git init -q .

fail() { echo "test-build.sh: $*" >&2; exit 1; }
builds() { said="$(scripts/build.sh "$@" --arch arm64 2>&1)" || fail "'$*' does not build: $said"; }
stops() {
    local words="$1"; shift
    if said="$(scripts/build.sh "$@" --arch arm64 2>&1)"; then fail "'$*' builds, and is to say: $words"; fi
    [[ "$said" == *"$words"* && "$said" != *'==>'* ]] || fail "'$*' says: $said"
}

stops 'the host-tools stage is not there' image
builds all
builds image
builds base

echo two > src/Hello/main.sb
stops 'scripts/build.sh base image' image
builds base
builds image

# A pin of the toolchain's is one of all after it; another is the base's alone.
sed -i.old 's/^    "zlib": {/&\
      "extra": 1,/' base/sources.json && rm base/sources.json.old
stops 'the base stage was made of something else' image
builds base image
sed -i.old 's/^    "glibc": {/&\
      "extra": 1,/' base/sources.json && rm base/sources.json.old
stops 'scripts/build.sh toolchain base' base
builds toolchain base image

echo '# more' >> docker/scripts/jinx-fetch
stops 'the host-tools stage was made of something else' base image
# A later one that is built now does not hide what is stale before it.
stops 'scripts/build.sh host-tools toolchain base image' toolchain image
builds all

FREE=20000000
stops 'only 20 GB are free' base
builds host-tools
echo 'test-build: a stale stage and a full disk stop the build'
