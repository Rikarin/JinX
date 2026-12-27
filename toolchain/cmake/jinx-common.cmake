# Shared body of the JinX cross-compilation toolchain files.
#
# Included by the per-arch files, which set JINX_TARGET_TRIPLE and
# CMAKE_SYSTEM_PROCESSOR first. Never use this file directly.
#
# Design: there is one Clang install for all targets, so cross-compiling is
# purely a matter of --target + --sysroot. No per-arch binutils prefix exists;
# the LLVM equivalents are used unconditionally.

if(NOT DEFINED JINX_TARGET_TRIPLE)
    message(FATAL_ERROR "Include a per-arch toolchain file, not jinx-common.cmake directly.")
endif()

set(CMAKE_SYSTEM_NAME Linux)

if(DEFINED ENV{JINX_TOOLCHAIN})
    set(JINX_TOOLCHAIN_DIR "$ENV{JINX_TOOLCHAIN}")
else()
    set(JINX_TOOLCHAIN_DIR "/opt/jinx/toolchain")
endif()

if(DEFINED ENV{JINX_SYSROOTS})
    set(JINX_SYSROOT "$ENV{JINX_SYSROOTS}/${JINX_TARGET_TRIPLE}")
else()
    set(JINX_SYSROOT "/opt/jinx/sysroots/${JINX_TARGET_TRIPLE}")
endif()

set(CMAKE_SYSROOT       "${JINX_SYSROOT}")
set(CMAKE_FIND_ROOT_PATH "${JINX_SYSROOT}")

set(CMAKE_C_COMPILER   "${JINX_TOOLCHAIN_DIR}/bin/clang")
set(CMAKE_CXX_COMPILER "${JINX_TOOLCHAIN_DIR}/bin/clang++")
set(CMAKE_ASM_COMPILER "${JINX_TOOLCHAIN_DIR}/bin/clang")

set(CMAKE_C_COMPILER_TARGET   "${JINX_TARGET_TRIPLE}")
set(CMAKE_CXX_COMPILER_TARGET "${JINX_TARGET_TRIPLE}")
set(CMAKE_ASM_COMPILER_TARGET "${JINX_TARGET_TRIPLE}")

# binutils replacements — one set, target-independent.
set(CMAKE_AR      "${JINX_TOOLCHAIN_DIR}/bin/llvm-ar")
set(CMAKE_RANLIB  "${JINX_TOOLCHAIN_DIR}/bin/llvm-ranlib")
set(CMAKE_NM      "${JINX_TOOLCHAIN_DIR}/bin/llvm-nm")
set(CMAKE_OBJCOPY "${JINX_TOOLCHAIN_DIR}/bin/llvm-objcopy")
set(CMAKE_OBJDUMP "${JINX_TOOLCHAIN_DIR}/bin/llvm-objdump")
set(CMAKE_STRIP   "${JINX_TOOLCHAIN_DIR}/bin/llvm-strip")
set(CMAKE_READELF "${JINX_TOOLCHAIN_DIR}/bin/llvm-readelf")

# LLD everywhere; the all-LLVM runtime (compiler-rt + libunwind + libc++) is the
# default, with libgcc_s/libstdc++ shipped only as compat libraries for programs built elsewhere.
add_link_options(-fuse-ld=lld)

# Look for headers and libraries in the sysroot, but keep using the *host* for
# executables — cmake needs to run pkg-config, python, generators and so on.
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM BOTH)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)

set(ENV{PKG_CONFIG_SYSROOT_DIR} "${JINX_SYSROOT}")
set(ENV{PKG_CONFIG_LIBDIR} "${JINX_SYSROOT}/usr/lib/pkgconfig:${JINX_SYSROOT}/usr/share/pkgconfig")
