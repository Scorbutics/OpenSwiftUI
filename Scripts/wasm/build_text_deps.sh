#!/bin/bash
# Builds FreeType and HarfBuzz as static wasm32-wasi libraries, with pkg-config files, so the
# CHarfBuzz system library target resolves to them in a WebAssembly build (see Docs/Wasm.md).
#
# Usage: build_text_deps.sh <swift-sdk-dir> <work-dir>
#   <swift-sdk-dir>  the wasm32-unknown-wasip1 directory of the Swift WebAssembly SDK
#   <work-dir>       where the sources are cloned and the libraries installed (<work-dir>/prefix)
#
# The versions are those the native Linux build links on Ubuntu 24.04, so both shape text alike.
set -euo pipefail

SDK_DIR="$1"
WORK_DIR="$2"
FREETYPE_TAG="${FREETYPE_TAG:-VER-2-13-2}"
HARFBUZZ_TAG="${HARFBUZZ_TAG:-8.3.0}"
PREFIX="$WORK_DIR/prefix"
SYSROOT="$SDK_DIR/WASI.sdk"
CLANG_DIR="$(dirname "$(readlink -f "$(command -v swift)")")"

mkdir -p "$WORK_DIR" "$PREFIX"
cd "$WORK_DIR"

[ -d freetype ] || git clone --depth 1 --branch "$FREETYPE_TAG" https://github.com/freetype/freetype.git
[ -d harfbuzz ] || git clone --depth 1 --branch "$HARFBUZZ_TAG" https://github.com/harfbuzz/harfbuzz.git

# WASI has setjmp only with the exception-handling proposal (-mllvm -wasm-enable-sjlj), which not
# every engine runs. FreeType jumps only out of its rasterizers (a full cell pool); OpenSwiftUI
# measures glyphs and never rasterizes them, so a jump there aborts instead.
python3 - freetype/include/freetype/config/ftstdlib.h <<'PY'
import sys
path = sys.argv[1]
source = open(path).read()
original = """#include <setjmp.h>

#define ft_jmp_buf     jmp_buf  /* note: this cannot be a typedef since  */
                                /*       `jmp_buf` is defined as a macro */
                                /*       on certain platforms            */

#define ft_longjmp     longjmp
#define ft_setjmp( b ) setjmp( *(ft_jmp_buf*) &(b) ) /* same thing here */
"""
wasi = """#ifdef __wasi__
#include <stdlib.h>
  /* No setjmp on wasm32-wasi without exception handling: see build_text_deps.sh. */
typedef struct { int unused; } ft_wasi_jmp_buf[1];
#define ft_jmp_buf          ft_wasi_jmp_buf
#define ft_longjmp( b, v )  abort()
#define ft_setjmp( b )      0
#else
""" + original + "#endif\n"
if "ft_wasi_jmp_buf" not in source:
    assert source.count(original) == 1, "ftstdlib.h changed: update build_text_deps.sh"
    open(path, "w").write(source.replace(original, wasi))
PY

# FreeType 2.13.2 asks for CMake 2.8; CMake 4 refuses a minimum under 3.5 unless told to configure anyway.
export CMAKE_POLICY_VERSION_MINIMUM="${CMAKE_POLICY_VERSION_MINIMUM:-3.5}"
cat > toolchain.cmake <<CMAKE
set(CMAKE_SYSTEM_NAME WASI)
set(CMAKE_SYSTEM_PROCESSOR wasm32)
set(CMAKE_C_COMPILER "$CLANG_DIR/clang")
set(CMAKE_CXX_COMPILER "$CLANG_DIR/clang++")
set(CMAKE_AR "$CLANG_DIR/llvm-ar" CACHE FILEPATH "")
set(CMAKE_RANLIB "$CLANG_DIR/llvm-ranlib" CACHE FILEPATH "")
set(CMAKE_C_COMPILER_TARGET wasm32-unknown-wasip1)
set(CMAKE_CXX_COMPILER_TARGET wasm32-unknown-wasip1)
set(CMAKE_SYSROOT "$SYSROOT")
set(CMAKE_C_FLAGS_INIT "-D_WASI_EMULATED_SIGNAL -D_WASI_EMULATED_MMAN")
set(CMAKE_CXX_FLAGS_INIT "-D_WASI_EMULATED_SIGNAL -D_WASI_EMULATED_MMAN -fno-exceptions -DHB_NO_MT")
set(CMAKE_FIND_ROOT_PATH "$PREFIX")
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_TRY_COMPILE_TARGET_TYPE STATIC_LIBRARY)
CMAKE

cmake -S freetype -B build-freetype -G Ninja -DCMAKE_TOOLCHAIN_FILE="$WORK_DIR/toolchain.cmake" \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$PREFIX" -DBUILD_SHARED_LIBS=OFF \
    -DFT_DISABLE_ZLIB=ON -DFT_DISABLE_BZIP2=ON -DFT_DISABLE_PNG=ON -DFT_DISABLE_HARFBUZZ=ON \
    -DFT_DISABLE_BROTLI=ON
cmake --build build-freetype
cmake --install build-freetype

cmake -S harfbuzz -B build-harfbuzz -G Ninja -DCMAKE_TOOLCHAIN_FILE="$WORK_DIR/toolchain.cmake" \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$PREFIX" -DBUILD_SHARED_LIBS=OFF \
    -DHB_HAVE_FREETYPE=ON -DHB_HAVE_GLIB=OFF -DHB_HAVE_ICU=OFF -DHB_HAVE_GOBJECT=OFF \
    -DHB_BUILD_SUBSET=OFF -DHB_BUILD_UTILS=OFF -DHB_BUILD_TESTS=OFF \
    -DFREETYPE_INCLUDE_DIRS="$PREFIX/include/freetype2" -DFREETYPE_LIBRARY="$PREFIX/lib/libfreetype.a"
cmake --build build-harfbuzz
cmake --install build-harfbuzz

# pkg-config files for the CHarfBuzz system library (its module map links harfbuzz and freetype).
mkdir -p "$PREFIX/lib/pkgconfig"
cat > "$PREFIX/lib/pkgconfig/harfbuzz.pc" <<PC
prefix=$PREFIX
Name: harfbuzz
Description: HarfBuzz and FreeType for wasm32-wasi
Version: $HARFBUZZ_TAG
Cflags: -I\${prefix}/include/harfbuzz -I\${prefix}/include/freetype2
Libs: -L\${prefix}/lib -lharfbuzz -lfreetype
PC
echo "Installed in $PREFIX"
