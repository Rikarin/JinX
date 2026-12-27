# CMake toolchain file: cross-compile to JinX/arm64.
#
#   cmake -DCMAKE_TOOLCHAIN_FILE=/usr/local/share/jinx/cmake/aarch64-jinx-linux-gnu.cmake ...

set(JINX_TARGET_TRIPLE "aarch64-jinx-linux-gnu")
set(CMAKE_SYSTEM_PROCESSOR "aarch64")

# Baseline: ARMv8.2-A. Chosen to cover Apple Silicon under virtualization and
# every server/laptop ARM64 part worth supporting, while staying below the
# features that would exclude Cortex-A55-class hardware.
set(JINX_ARCH_FLAGS "-march=armv8.2-a")

include("${CMAKE_CURRENT_LIST_DIR}/jinx-common.cmake")

string(APPEND CMAKE_C_FLAGS_INIT   " ${JINX_ARCH_FLAGS}")
string(APPEND CMAKE_CXX_FLAGS_INIT " ${JINX_ARCH_FLAGS}")
