#!/bin/bash
# Builds OpenSwiftUI (and OpenSwiftUICore with its dependencies) for wasm32-unknown-wasip1 with the
# Swift WebAssembly SDK, on the Compute backend. What each step works around is in Docs/Wasm.md.
#
# Usage: Scripts/build_wasm.sh [swift build arguments...]
#   e.g. Scripts/build_wasm.sh --product OpenSwiftUI
#        Scripts/build_wasm.sh --product HeadlessWasmExample -c release
#
# Environment:
#   SWIFT_SDK_ID     the installed Swift SDK (default swift-6.3.3-RELEASE_wasm; `swift sdk list`)
#   WASM_WORK_DIR    where Compute and the text libraries are built (default .build-wasm-deps)
#   WASM_SCRATCH     the SwiftPM scratch path (default .build-wasm)
#   WASM_PACKAGE_DIR the package to build (default this one): another package that depends on this
#                    checkout, an app's host. Give it a WASM_SCRATCH of its own.
#   OPENSWIFTUI_TEXT_HARFBUZZ=0  builds without HarfBuzz/FreeType (approximate text advances)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

SWIFT_SDK_ID="${SWIFT_SDK_ID:-swift-6.3.3-RELEASE_wasm}"
WASM_WORK_DIR="$(mkdir -p "${WASM_WORK_DIR:-$ROOT/.build-wasm-deps}" && cd "${WASM_WORK_DIR:-$ROOT/.build-wasm-deps}" && pwd)"
WASM_SCRATCH="${WASM_SCRATCH:-$ROOT/.build-wasm}"
PACKAGE=(--package-path "${WASM_PACKAGE_DIR:-$ROOT}" --scratch-path "$WASM_SCRATCH")

SDK_DIR="$(swift sdk configure --show-configuration "$SWIFT_SDK_ID" wasm32-unknown-wasip1 2>/dev/null \
    | sed -n 's/^sdkRootPath: \(.*\)\/WASI.sdk$/\1/p')"
if [ -z "$SDK_DIR" ]; then
    SDK_DIR="$(find "$HOME/.swiftpm/swift-sdks" "$HOME/.config/swiftpm/swift-sdks" -maxdepth 3 \
        -type d -path "*$SWIFT_SDK_ID*/wasm32-unknown-wasip1" 2>/dev/null | head -1)"
fi
[ -d "$SDK_DIR" ] || { echo "Swift SDK $SWIFT_SDK_ID not found: install it with 'swift sdk install'" >&2; exit 1; }

# The backend and the platform defaults of a Linux build, without the Linux-only pieces.
export OPENSWIFTUI_OPENATTRIBUTESHIMS_COMPUTE=1
export OPENSWIFTUI_OPENATTRIBUTESHIMS_ATTRIBUTEGRAPH=0
export OPENSWIFTUI_OPENATTRIBUTESHIMS_COMPUTE_BINARY=0
export OPENSWIFTUI_OPENATTRIBUTESHIMS_COMPUTE_SOURCE_VERSION="${OPENSWIFTUI_OPENATTRIBUTESHIMS_COMPUTE_SOURCE_VERSION:-0.6.4-bugfix.2}"
export OPENSWIFTUI_COMPATIBILITY_TEST=0
export OPENSWIFTUI_LINK_TESTING=0
export OPENSWIFTUI_RENDER_GTK=0
export OPENSWIFTUI_WERROR=0
# OpenRenderBox adds -I <toolchain>/usr/lib/swift for CoreFoundation, which in a cross build defines
# the host's CoreFoundation modules beside the SDK's. The repository's header-only copy works for
# both the host tools and the wasm target.
export OPENRENDERBOX_LIB_SWIFT_PATH="$ROOT/Sources/SwiftCorelibs/include"

# 1. HarfBuzz and FreeType for wasm32-wasi, found by the CHarfBuzz system library via pkg-config.
export OPENSWIFTUI_TEXT_HARFBUZZ="${OPENSWIFTUI_TEXT_HARFBUZZ:-1}"
if [ "$OPENSWIFTUI_TEXT_HARFBUZZ" = "1" ]; then
    if [ ! -f "$WASM_WORK_DIR/text/prefix/lib/pkgconfig/harfbuzz.pc" ]; then
        "$ROOT/Scripts/wasm/build_text_deps.sh" "$SDK_DIR" "$WASM_WORK_DIR/text"
    fi
    export PKG_CONFIG_PATH="$WASM_WORK_DIR/text/prefix/lib/pkgconfig"
fi

# 2. Compute, patched for wasm32-wasi (Scripts/wasm/Compute-wasi.patch), in place of the checkout.
COMPUTE_DIR="$WASM_WORK_DIR/Compute"
if [ ! -d "$COMPUTE_DIR" ]; then
    git clone --branch "$OPENSWIFTUI_OPENATTRIBUTESHIMS_COMPUTE_SOURCE_VERSION" \
        https://github.com/OpenSwiftUIProject/Compute.git "$COMPUTE_DIR"
    git -C "$COMPUTE_DIR" submodule update --init
    git -C "$COMPUTE_DIR" apply "$ROOT/Scripts/wasm/Compute-wasi.patch"
fi
swift package "${PACKAGE[@]}" resolve
if ! python3 - "$WASM_SCRATCH/workspace-state.json" "$COMPUTE_DIR" <<'PY'
import json, sys
state = json.load(open(sys.argv[1]))
edited = [d["state"] for d in state["object"]["dependencies"] if d["packageRef"]["identity"] == "compute"]
sys.exit(0 if edited and edited[0].get("name") == "edited" and edited[0].get("path") == sys.argv[2] else 1)
PY
then
    # Edited against another clone, or not at all.
    swift package "${PACKAGE[@]}" unedit --force Compute 2>/dev/null || true
    swift package "${PACKAGE[@]}" edit Compute --path "$COMPUTE_DIR"
fi

if [ "$#" -gt 0 ]; then BUILD_ARGS=("$@"); else BUILD_ARGS=(--product OpenSwiftUI); fi

# Swift 6.3.3 aborts in its cross-module optimization pass (`forAbstract` at ASTContext.cpp) on
# OpenSwiftUICore for wasm32 in release builds: turn the pass off there (Docs/Wasm.md).
for ((i = 0; i < ${#BUILD_ARGS[@]}; i++)); do
    case "${BUILD_ARGS[i]}" in
        -c|--configuration) [ "${BUILD_ARGS[i+1]:-}" = release ] && BUILD_ARGS+=(-Xswiftc -disable-cmo) ;;
        -c=release|--configuration=release) BUILD_ARGS+=(-Xswiftc -disable-cmo) ;;
    esac
done

# 3. The build. wasi-libc's emulated signal, mman, process clocks and getpid are compiled in here;
# an executable links their libraries itself (Docs/Wasm.md), since -Xlinker also reaches host tools.
swift build --swift-sdk "$SWIFT_SDK_ID" "${PACKAGE[@]}" \
    -Xcc -D_WASI_EMULATED_SIGNAL -Xcc -D_WASI_EMULATED_MMAN \
    -Xcc -D_WASI_EMULATED_PROCESS_CLOCKS -Xcc -D_WASI_EMULATED_GETPID \
    "${BUILD_ARGS[@]}"
