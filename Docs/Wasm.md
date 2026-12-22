# WebAssembly (wasm32-wasi)

OpenSwiftUICore and OpenSwiftUI build for `wasm32-unknown-wasip1` with the Swift WebAssembly SDK, on
the Compute backend, so the headless renderer (`_HeadlessRenderer`, [LinuxHeadless.md](LinuxHeadless.md))
runs in a WASI runtime or a browser.

    swift sdk install <swift-6.3.3-RELEASE_wasm.artifactbundle.tar.gz>
    Scripts/build_wasm.sh                                  # --product OpenSwiftUI
    Scripts/build_wasm.sh --product HeadlessWasmExample    # the example executable

Toolchain: Swift 6.3.3 (`swift-6.3.3-RELEASE`, the version CI uses on Linux) and the matching SDK
`swift-6.3.3-RELEASE_wasm` (target `wasm32-unknown-wasip1`). The script needs `git`, `python3`,
`cmake` and `ninja` for the dependencies it builds.

## What blocked the build, and how it is handled

Each item is a blocker the build hit, in the order it hit them.

| Blocker | Where | Handling |
| --- | --- | --- |
| `signal.h` refuses to compile without `_WASI_EMULATED_SIGNAL` in a C target of a dependency (OpenRenderBox's CoreFoundation include) | dependencies | The script passes `-Xcc -D_WASI_EMULATED_SIGNAL` (and `MMAN`, `PROCESS_CLOCKS`, `GETPID`) to every C/C++ compilation. Package.swift already defines `_WASI_EMULATED_SIGNAL` for this package's own targets. |
| OpenRenderBox adds `-I <toolchain>/usr/lib/swift` for CoreFoundation: in a cross build it is the host's, whose module maps redefine the SDK's (`redefinition of module 'CoreFoundation'`). A single path cannot fit both, because SwiftPM also builds host ("-tool") variants of the targets | OpenRenderBox | `OPENRENDERBOX_LIB_SWIFT_PATH` points at this repository's header-only `Sources/SwiftCorelibs/include`, which has no module maps: it works for the host tools and the wasm target alike. No change to OpenRenderBox. |
| Compute (the attribute graph) is not ported to WASI | Compute | Built from a clone with `Scripts/wasm/Compute-wasi.patch` (below), put in place of the checkout with `swift package edit`. |
| OpenCombineFoundation needs `OperationQueue`, `URLSession` and locks WASI's Foundation does not have | OpenCombine | Package.swift links OpenCombineFoundation on every platform but WASI. Its only user, `ProgressView(_: Foundation.Progress)`, is compiled out on WASI, whose Foundation has no `Progress`. |
| `dladdr` | OpenSwiftUI_SPI `getSymbolPathName` | Returns nil on WASI: there is no dynamic loader. |
| No `Dispatch` module, no run loop (`RunLoop.add`, `RunLoop.perform`), no `Thread`, no `pthread_key_t` | OpenSwiftUICore, OpenSwiftUI | `WASIMainQueue` (`OpenSwiftUICore/Util/WASIMainQueue.swift`) holds what other platforms send to the main queue or a main run loop timer; `ViewRendererHost.render` drains it after each frame, with the animation listeners that wait 10 ms on the main queue elsewhere (`Transaction.dispatchPendingAnimationListeners()`). `ThreadSpecific` holds one value (WASI runs one thread). The test host's run-loop turns drain the queue instead. |
| `#error("Unsupported Platform")` where only Darwin and Glibc were expected | `StandardLibraryAdditions.swift`, `EventDebug.swift` | `WASILibc` next to them. |
| `O_CREAT`/`O_TRUNC` are not imported from WASILibc | `ArchiveData(url:)` | `FileManager.createFile` and `FileHandle(forWritingTo:)` on WASI. |
| HarfBuzz and FreeType (text shaping and measuring) are system libraries | CHarfBuzz | `Scripts/wasm/build_text_deps.sh` builds the same versions the native build links on Ubuntu 24.04 (HarfBuzz 8.3.0, FreeType 2.13.2) as static wasm libraries with a `harfbuzz.pc`, and the build finds them through `PKG_CONFIG_PATH`. FreeType's `setjmp` (WASI has it only with the exception-handling proposal) is replaced by an abort: only its rasterizers jump, and OpenSwiftUI measures glyphs, never rasterizes them. Without them, `OPENSWIFTUI_TEXT_HARFBUZZ=0` gives approximate advances. |
| `-Xlinker` flags also reach the host tools' links (`cannot find -lwasi-emulated-signal` from `ld.gold`) | SwiftPM | The library build passes none. An executable declares the emulation libraries in its own `linkerSettings`, for WASI only. |
| GTK (`OPENSWIFTUI_RENDER_GTK`) | CGTK | Off for WASI. |

Linking and running an executable (`HeadlessWasmExample`) then hit:

| Blocker | Where | Handling |
| --- | --- | --- |
| `__cxa_throw`, `__cxa_allocate_exception` undefined: libc++'s templates throw, and wasm32-wasi has no exceptions without the exception-handling proposal | Compute | Compute is compiled with `-fno-exceptions` on WASI (in the patch): those throws abort. Compute catches nothing. |
| `CFRunLoop*` and `CFRunLoopTimer*` undefined: WASI's CoreFoundation has no run loop, and Foundation's `Timer` needs one | OpenSwiftUICore | `RunLoop.addObserver` (the global transactions' flush) goes through `WASIMainQueue`; `withDelay` and the run-loop helpers are not built for WASI; `EventBindingManager`'s event timer is a `WASIMainQueue.Timer`. |
| `RuntimeError: unreachable` at `signature_mismatch:…`: the linker replaces a call whose signature differs from the callee's with a trap. Swift calls a function declared with `@_silgen_name` with its own calling convention, which on WebAssembly takes two more parameters (`swiftself`, `swifterror`) than the C function it names. On 64-bit native targets the two agree by accident. 18 such stubs: Compute's 17 `IAG…` entry points and `swift_conformsToProtocol` | Compute, OpenSwiftUICore | Compute defines those 17 functions with the Swift calling convention on WebAssembly (`IAG_SILGEN_CC`, in the patch); OpenSwiftUICore declares `swift_conformsToProtocol` with `@_extern(c)` on WASI. `grep -ao "signature_mismatch:[A-Za-z0-9_$]*" <module>.wasm` lists any that remain: none do. |
| `Bundle.main` traps (`unreachable` in its initializer) when `argv[0]` is a relative path | Foundation on WASI | Run the module with its absolute path as `argv[0]`: `Scripts/wasm/run_wasi.mjs` does; with wasmtime, pass an absolute path. |
| Node 22 crashes (segmentation fault in the engine) compiling the 178 MB debug module | Node | `Scripts/wasm/run_wasi.mjs` needs Node 24 or later. |
| About half the runs trap (`out of bounds memory access` in `swift_retain`, from `IAGGraphReadCachedAttribute`), varying with Swift's per-process hash seed; none with `SWIFT_DETERMINISTIC_HASHING=1`. Compute's `ClosureFunction` retains the context of the closure it is given. `IAGGraphInternAttributeType` and `IAGGraphReadCachedAttribute` take *non-escaping* Swift closures, whose context lives on the caller's stack with no initialized object header: the retain reads stack garbage as refcount bits. A 32-bit refcount word of garbage (here, hash values left on the stack) sets the side-table bit about half the time, and the runtime follows a garbage pointer. On 64-bit native targets the flag is the top bit of a 64-bit word, which stack garbage rarely sets, so the bug mostly goes unnoticed there | Compute | `ClosureFunction` can borrow a context (no retain, no release); those two entry points borrow, since they call the closure only during the call (in the patch). 20 runs after the fix, 10 under wasmtime and 10 under Node, with random hash seeds: no trap, and every output byte-identical. Worth sending upstream: the native retain of a stack context is undefined behaviour too. |
| `Fatal error: Unexpectedly found nil` in `ConditionalMetadata` (the first `if`/`else` in a view body that the browser module mounts): `genericType(at:)` read a type's generic arguments 16 bytes past its metadata plus 8 per argument, a 64-bit layout | OpenSwiftUICore `AttributeGraphAdditions.swift` | The offset is pointer-sized: `(index + 2) * MemoryLayout<UnsafeRawPointer>.stride`. The value is the same on 64-bit. |
| `RuntimeError: table index is out of bounds`, then `null function or signature mismatch`, calling a type's metadata accessor from its descriptor (`ConditionalMetadata`'s `_CaseVisitor`). A descriptor's relative function pointer is an absolute table index on WebAssembly, not an offset. The accessor also has the Swift calling convention, which a `@convention(c)` cast does not match on WebAssembly | OpenSwiftUICore `ConditionalMetadata.swift` | On WASI the field is read as the table index and called through `_OpenSwiftUI_callMetadataAccessor2` (`OpenSwiftUI_SPI/Util/MetadataAccessor.c`, a `swiftcall` function pointer). Other platforms are unchanged. |
| `null function or signature mismatch` in `AnyLocation.==` (`@State` compared with `compareValues`): Compute's `Compare.cpp` stepped over an existential's metadata with a hard-coded `+ 8` | Compute | `sizeof(void *)` (in the patch). |

### Compute on WASI (`Scripts/wasm/Compute-wasi.patch`)

Against `OpenSwiftUIProject/Compute` `0.6.4-bugfix.2`, the version CI builds from source. To be sent
upstream; until then the script applies it.

- **Data region.** The table reserves a region with `mmap` and grows it by mapping a `memfd` twice, so
  raw pointers into the old mapping stay valid. WebAssembly has neither virtual memory nor shared
  mappings: the region is one 64 MB `aligned_alloc` from the start, and running out of it is a
  precondition failure ("exhausted data space"). `madvise`/`mprotect` are skipped. **64 MB is a guess**:
  a large app's graph may need more, and every lagoon pays for it up front in linear memory.
- **32-bit.** `static_assert`s on 64-bit layouts are kept for 64-bit only. Hash tables keep keys and
  values in a pointer: the context ids and the trace recorder's image ids are pointer-sized on 32-bit.
- **SHA-1** (metadata cache keys): a portable implementation (`Sources/Platform/sha1.cpp`), as there is
  no CommonCrypto or OpenSSL.
- **swiftDemangle** is not in the SDK: Compute uses the runtime's own demangler
  (`SWIFT_INLINE_NAMESPACE=__runtime`, the namespace libswiftCore builds it in).
- `syslog` becomes standard error; `uuid` has a header-only stand-in; no `execinfo`; `uint` → `unsigned`.
- `SwiftCorelibsCoreFoundation` and `_GNU_SOURCE` apply to WASI as to Linux.
- **Equatable lookups** (`Metadata.cpp`). For each new type, Compute asks Swift whether it is Equatable,
  and Swift reads every conformance of the program to say no: about 1 ms in a browser, dozens of times
  for a new screen. The program is one static image, so its Equatable conformances are read once. A type
  without one is answered at once, and so is a generic one (`ModifiedContent<…>`) whose conformance needs
  a part that has none; what is left is asked of Swift. Checked against Swift's own answer for the 1,650
  types the sample apps use.

## Running

    Scripts/build_wasm.sh --product HeadlessWasmExample
    node Scripts/wasm/run_wasi.mjs .build-wasm/debug/HeadlessWasmExample.wasm > wasm.json
    python3 Scripts/wasm/run_wasmtime.py .build-wasm/debug/HeadlessWasmExample.wasm > wasm.json   # wasmtime
    wasmtime run --dir / "$PWD/.build-wasm/debug/HeadlessWasmExample.wasm" > wasm.json      # its CLI, the same

The module reads the font (`OPENSWIFTUI_FONT`, else the first of `PlatformFontFace.searchPaths`)
and writes its asset catalog through WASI, so the runtime must give it the file system (`--dir /`)
and the same environment as the native run.

## Release builds

    Scripts/build_wasm.sh --product HeadlessWasmBrowser -c release

- **Compiler crash.** Swift 6.3.3 aborts in cross-module optimization (`forAbstract` at
  `ASTContext.cpp:5924`, in the `CrossModuleOptimization` pass) while compiling `OpenSwiftUICore` for
  wasm32 with `-O`. The script passes `-Xswiftc -disable-cmo` for release builds.
- **Output.** The release `HeadlessWasmExample` prints the same snapshot as the debug one, byte for
  byte.
- **Browser tests.** motu's `packages/ios-wasm` tests pass with the stripped release
  `HeadlessWasmBrowser`.
- **Size of `HeadlessWasmBrowser`:**

  | Build | Size |
  | --- | --- |
  | debug | 178 MB |
  | release, as built (with `-g`) | 163 MB |
  | release, `llvm-objcopy --strip-debug` (keeps the `name` section) | 95 MB |
  | release, `llvm-objcopy --strip-all` | 74 MB (25 MB with `gzip -9`) |

  Of the stripped 74 MB, code is 32 MB and data is 40 MB. About 30 MB of the data is ICU's data
  (`icudt76l`), which Foundation's internationalization layer links in. That is the next thing to
  cut.

## In a browser

`HeadlessWasmBrowser` is the same engine built as a WASI *reactor*. It has no `main` loop. The
page calls its exports, which are listed in `Sources/HeadlessWasmBrowser/Exports.swift`:
- motu's NRP requests (`motu_request`);
- one live frame at the page's time (`motu_live_frame`);
- when the next frame is wanted (`motu_next_frame_in`);
- pointer and keyboard input (`motu_pointer`, `motu_key`);
- the island's events (`motu_events`).

A frame is a binary display list (`BinaryDisplayList.md`) at `motu_frame_ptr` / `motu_frame_len`.

    Scripts/build_wasm.sh --product HeadlessWasmBrowser

The page, its workers and their tests are in motu's `packages/ios-wasm` (branch `ios-wasm`).

## Behaviour that differs on WASI

- Work sent to the main queue or a run-loop timer runs after the next frame a host renders, not on a
  clock of its own. A headless host renders frames anyway; nothing in a single settled render waits
  for it. Timers fire at the first frame after their deadline (wall clock).
- `ProgressView(_: Foundation.Progress)` does not exist.
- Geometry is `Float`: on wasm32 `CGFloat` is `Float` and `Int` is 32 bits (Foundation's choice for
  32-bit targets). See the comparison below.

## Native and wasm display lists

### The rule: within 1 device pixel

On wasm32 `CGFloat` is `Float` (swift-corelibs-foundation makes it `Float` on 32-bit targets, and
`Int` is 32 bits too), where native Linux and Apple platforms have `Double`. Geometry computed in
`Float` is not bit for bit the geometry computed in `Double`, so a wasm display list is compared
with the native one **within 1 device pixel (1/scale pt)**, and only in two known ways:

- **float precision**: the two numbers are within 1e-4 pt;
- **half-pixel tie**: the value lands exactly on a half pixel at the snapshot's scale, and `Double`
  and `Float` round it to neighbouring pixels. Either the native value at scale is within 1e-3 px
  of n + 0.5 and the two round to neighbouring pixels, or, for a value that is already rounded to
  the pixel grid, both are on the grid within 1e-3 px and one pixel apart: the value before
  rounding was the half pixel between them.

Everything else must be equal: structure, kinds, identities, colours, opacities, text, word
breaks, symbol and image names. Paths are parsed and compared point by point with the same
tolerances, since a `Float` prints differently from a `Double` with the same value.
`Scripts/wasm/compare_snapshots.py native.json wasm.json` applies the rule, lists each tolerated
difference with its class, and exits 0 only when nothing else differs
(`Scripts/wasm/test_compare_snapshots.py` tests it).

Exact `Double` parity waits for a memory64 build (wasm64, where `CGFloat` is `Double`), which the
Swift WebAssembly SDK does not offer yet.

### The example

`HeadlessWasmExample` (`Sources/HeadlessWasmExample/main.swift`) renders a `VStack` of two texts, a
rounded rectangle and a catalog image through `_HeadlessRenderer` (settled, width 402, scale 3),
checks that its binary display list reads back to the same snapshot, and prints the snapshot as
JSON. It was built natively for Linux and for wasm32-wasi from the same commit, with the same font
(DejaVu Sans, the first of the search paths on the machine that ran it) and the same HarfBuzz and
FreeType versions. The wasm module ran under wasmtime 51.0.0 (`Scripts/wasm/run_wasmtime.py`) and
Node 24.24 (`Scripts/wasm/run_wasi.mjs`), 10 runs each: all 20 outputs are byte-identical.

**Result: within 1 device pixel** (exit 0): the same 4 items in the same order, with the same
kinds, identities, colours, opacities, text, word breaks (3 and 8 runs), weights, point sizes and
image file, and

- **91 float precision**: 27 frame, baseline and glyph-offset numbers and 64 points of the rounded
  rectangle's path (where `146.27699279785156` is printed for native's `146.277`). The largest is
  1e-5 pt, the footnote's first word offset (0.1382650 pt natively, 0.1382752 pt in wasm).
- **1 half-pixel tie**: the footnote's x is 31.333 pt natively and 31 pt in wasm. The text is
  339.667 pt wide in 402, so it is centred at (402 − 339.667) / 2 = 31.1667 pt = 93.5 px at
  scale 3. Pixel rounding takes 93.50000000000001 (`Double`) up to 94 px and 93.499997 (`Float`)
  down to 93 px.

None of this is a behaviour of the view: it is the precision of `CGFloat`. A half-pixel tie moves
an edge by one pixel, and ties are frequent at scale 3 with centred content, so a pixel comparison
of rendered frames should expect them too.
