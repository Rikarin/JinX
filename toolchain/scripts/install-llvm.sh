#!/usr/bin/env bash
# install-llvm.sh — install the one Clang/LLD that cross-compiles everything
# JinX ships, for every target.
#
# It is the LLVM project's own release build, pinned like every other source.
# Building it here took hours and gave the same compiler. The archive holds far
# more than is needed (libraries, clang-tidy, flang, mlir), so only the tools
# below are unpacked.
#
# The runtimes in the archive are for the build machine and are left out:
# compiler-rt, libunwind and libc++ are built per target, against a sysroot
# with JinX's glibc in it, by build-sysroot.sh.

# shellcheck source=./jinx-toolchain-lib.sh
. /usr/local/lib/jinx/scripts/jinx-toolchain-lib.sh

# The machine this runs on, not the one JinX is built for.
case "$(uname -m)" in
    aarch64) pin='llvm-arm64'  ;;
    x86_64)  pin='llvm-x86_64' ;;
    *) die "no prebuilt LLVM is pinned for a $(uname -m) host" ;;
esac

version="$(jinx-fetch --version "$pin")"
major="${version%%.*}"
[ "$version" = "$(jinx-fetch --version llvm-project)" ] \
    || die "$pin is $version, but the runtimes come from llvm-project $(jinx-fetch --version llvm-project)"

# What recipes and build systems call by name, the kernel's LLVM=1 among them.
tools=(clang clang++ clang-cpp ld.lld llvm-ar llvm-ranlib llvm-nm llvm-objcopy
       llvm-strip llvm-objdump llvm-readelf llvm-size llvm-strings llvm-dwarfdump)
# What those are symlinks to. Not checked by itself below: a bare `lld` refuses
# to run, whatever it is asked.
targets=("clang-$major" lld llvm-readobj)

log "Installing LLVM $version ($pin)"
archive="$(jinx-fetch "$pin")"

patterns=("*/lib/clang/$major/include")
for tool in "${tools[@]}" "${targets[@]}"; do patterns+=("*/bin/$tool"); done

mkdir -p "$JINX_TOOLCHAIN"
tar --extract --file "$archive" --directory "$JINX_TOOLCHAIN" \
    --strip-components=1 --wildcards --no-same-owner "${patterns[@]}"

for tool in "${tools[@]}"; do
    "$JINX_TOOLCHAIN/bin/$tool" --version >/dev/null \
        || die "$tool is missing from the archive or does not run"
done
"$JINX_TOOLCHAIN/bin/clang" --version

# One compiler for both machines is the premise, so it is asserted here.
for triple in aarch64-jinx-linux-gnu x86_64-jinx-linux-gnu; do
    printf 'int main(void){return 0;}\n' > "$JINX_BUILD/probe.c"
    "$JINX_TOOLCHAIN/bin/clang" --target="$triple" -c "$JINX_BUILD/probe.c" \
        -o "$JINX_BUILD/probe-$triple.o" -nostdinc \
        || die "clang cannot generate code for $triple"
    step "code generation OK for $triple"
done
rm -f "$JINX_BUILD"/probe*.o "$JINX_BUILD/probe.c"

log "LLVM installed: $(du -sh "$JINX_TOOLCHAIN" | cut -f1)"
