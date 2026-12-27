# shellcheck shell=bash
# Common prelude for the Phase 1 toolchain build scripts.
#
# Sourced, never executed. Defines the arch table (the shell-side twin of
# scripts/lib.sh) plus a few logging helpers.

set -euo pipefail

: "${JINX_TOOLCHAIN:=/opt/jinx/toolchain}"
: "${JINX_SYSROOTS:=/opt/jinx/sysroots}"
: "${JINX_BUILD:=/build}"
# Parallelism is bounded by memory, not by cores.
#
# The heavy translation units of GCC and LLVM peak well over a gigabyte each,
# so `-j$(nproc)` can OOM a Docker Desktop VM with its default 8 GB on a 10-core
# machine. Derive the job count from RAM and take the lower of the two.
: "${MEM_PER_JOB_MB:=1536}"
if [ -z "${JOBS:-}" ]; then
    _cpu_jobs="$(nproc)"
    _mem_total_mb="$(awk '/MemTotal/ {print int($2 / 1024)}' /proc/meminfo)"
    _mem_jobs="$((_mem_total_mb / MEM_PER_JOB_MB))"
    [ "$_mem_jobs" -lt 1 ] && _mem_jobs=1
    if [ "$_mem_jobs" -lt "$_cpu_jobs" ]; then JOBS="$_mem_jobs"; else JOBS="$_cpu_jobs"; fi
    if [ "$_mem_jobs" -lt "$_cpu_jobs" ]; then
        printf '\033[1;33mnote: limiting to %s jobs (%s cores, %s MiB RAM). Giving Docker more memory speeds this up substantially.\033[0m\n' \
               "$JOBS" "$_cpu_jobs" "$_mem_total_mb"
    fi
fi
export JOBS

# jinx_prepare_objdir <objdir> <key...> — make an out-of-tree build directory
# ready, reusing it only when a *completed* build of the same inputs is in it.
#
# Build trees live in a BuildKit cache mount so an interrupted build can resume,
# and steps skip `configure` when a Makefile already exists. That combination is
# a trap in two different ways. Bump a pinned version and the stale tree gets
# reused, so the build silently produces the *previous* version. Interrupt a
# build — kill the container, lose the daemon — and the next run resumes into a
# half-configured tree instead: GCC pass 1 comes back as an installed xgcc with
# no cc1 beside it, dies with "cannot execute 'cc1'", and dies the same way on
# every retry forever, because nothing in the loop can tell that tree from a
# good one.
#
# Both failures come from what the stamp was allowed to mean. It used to be
# written here, before the build, so it recorded "these inputs were configured".
# It now records "this tree was built and installed" and is written only by
# jinx_finish_objdir, after the stage's `make install` returns. A directory
# without a matching stamp is then, by construction, either half-built or built
# from other inputs — and both want the same treatment.
#
# The `[ -f Makefile ] || configure` test at the call sites survives this and
# means something narrower now: the tree is either empty or complete, so a
# Makefile can only belong to a complete one. Skipping configure for it is a
# saving on a known-good tree rather than the license to resume into rubble it
# used to be.
declare -A _jinx_objdir_key

jinx_prepare_objdir() {
    local objdir="$1"; shift
    local stamp="$objdir/.jinx-complete"

    _jinx_objdir_key["$objdir"]="$*"

    if [ -f "$stamp" ] && [ "$(cat "$stamp")" = "$*" ]; then
        return 0
    fi

    if [ -e "$stamp" ]; then
        step "inputs changed — discarding stale build tree $objdir"
    elif [ -e "$objdir" ]; then
        step "no completed build recorded — discarding partial build tree $objdir"
    fi
    rm -rf "$objdir"
    mkdir -p "$objdir"
}

# jinx_finish_objdir <objdir> — record that this tree built and installed.
#
# The key is taken from the matching jinx_prepare_objdir rather than passed a
# second time. A stamp is only worth anything if it covers *every* configure
# input, and re-spelling a twenty-flag argument list at a second call site is
# exactly how one of the two copies quietly loses a flag.
jinx_finish_objdir() {
    local objdir="${1:?usage: jinx_finish_objdir <objdir>}"
    printf '%s' "${_jinx_objdir_key[$objdir]?jinx_finish_objdir: no jinx_prepare_objdir ran for $objdir}" \
        > "$objdir/.jinx-complete"
}

log()  { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
step() { printf '\033[1;33m  -> %s\033[0m\n' "$*"; }
die()  { printf '\033[1;31mERROR: %s\033[0m\n' "$*" >&2; exit 1; }

# GNU make's built-in link rule is `LINK.o = $(CC) $(LDFLAGS) $(TARGET_ARCH)`,
# and make imports variables from the environment. An exported TARGET_ARCH=arm64
# therefore appends a bare `arm64` to every implicit link command, which the
# linker reads as a missing input file — glibc fails deep in its build with
# "cannot find arm64". Hence JINX_ARCH, and hence this guard: any inherited
# TARGET_ARCH is removed before a single make is invoked.
unset TARGET_ARCH

# jinx_set_arch <arm64|x86_64> — export everything downstream needs.
jinx_set_arch() {
    JINX_ARCH="${1:?usage: jinx_set_arch <arm64|x86_64>}"

    case "$JINX_ARCH" in
        arm64)
            TARGET_TRIPLE='aarch64-jinx-linux-gnu'
            KERNEL_ARCH='arm64'
            QEMU='qemu-aarch64-static'
            ARCH_FLAGS='-march=armv8.2-a'
            ;;
        x86_64)
            TARGET_TRIPLE='x86_64-jinx-linux-gnu'
            KERNEL_ARCH='x86_64'
            QEMU='qemu-x86_64-static'
            ARCH_FLAGS='-march=x86-64-v2'
            ;;
        *)
            die "unknown architecture '$JINX_ARCH' (expected arm64 or x86_64)"
            ;;
    esac

    SYSROOT="$JINX_SYSROOTS/$TARGET_TRIPLE"
    export JINX_ARCH TARGET_TRIPLE KERNEL_ARCH QEMU ARCH_FLAGS SYSROOT
}

# The minimum kernel glibc will assume. Nothing in JinX targets anything
# older, and raising it removes a pile of legacy syscall fallbacks.
export JINX_MIN_KERNEL='5.15'
