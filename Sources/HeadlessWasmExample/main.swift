//
//  main.swift
//  HeadlessWasmExample
//
//  Renders one view through `_HeadlessRenderer` and prints its snapshot as JSON, built the same for
//  Linux and for wasm32-wasi so the two display lists can be compared (Docs/Wasm.md).
//
//  Usage: HeadlessWasmExample [catalog directory]
//    The image is read from an asset catalog this program writes in the directory (default
//    /tmp/headless-wasm-example), named to the engine by OPENSWIFTUI_ASSET_CATALOGS. Under a WASI
//    runtime the directory and the font (OPENSWIFTUI_FONT) must be reachable: `wasmtime --dir /`.

import Foundation
@_spi(Headless) import OpenSwiftUI
@_spi(Headless) import OpenSwiftUICore

/// An asset catalog with one image set, as Apple's Asset Catalog Format Reference lays it out. The
/// engine reads only a PNG's signature and header.
func writeCatalog(in directory: String) throws -> String {
    let root = URL(fileURLWithPath: directory).appendingPathComponent("Assets.xcassets")
    let set = root.appendingPathComponent("wave.imageset")
    try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
    let contents = #"{"images":[{"filename":"wave@2x.png","idiom":"universal","scale":"2x"}],"info":{"version":1,"author":"xcode"}}"#
    try Data(contents.utf8).write(to: set.appendingPathComponent("Contents.json"))
    var png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 13, 0x49, 0x48, 0x44, 0x52])
    for value: UInt32 in [64, 48] { withUnsafeBytes(of: value.bigEndian) { png.append(contentsOf: $0) } }
    png.append(contentsOf: [8, 6, 0, 0, 0, 0, 0, 0, 0])
    try png.write(to: set.appendingPathComponent("wave@2x.png"))
    return root.path
}

struct ExampleView: View {
    var body: some View {
        VStack(spacing: 12) {
            Text("Hello from OpenSwiftUI")
                .font(.title2)
                .bold()
            Text("The same display list, natively and in WebAssembly.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.blue)
                .frame(width: 160, height: 90)
            Image("wave")
        }
        .padding(20)
    }
}

let arguments = CommandLine.arguments
let directory = arguments.count > 1 ? arguments[1] : "/tmp/headless-wasm-example"
do {
    setenv("OPENSWIFTUI_ASSET_CATALOGS", try writeCatalog(in: directory), 1)
} catch {
    FileHandle.standardError.write(Data("cannot write the catalog in \(directory): \(error)\n".utf8))
    exit(1)
}

let renderer = _HeadlessRenderer(rootView: AnyView(ExampleView()), width: 402, scale: 3)
let snapshot = renderer.render()

// The binary form must read back to the same snapshot on this platform too.
guard (try? _HeadlessSnapshot(binary: snapshot.binaryEncoded())) == snapshot else {
    FileHandle.standardError.write(Data("the binary display list does not round-trip\n".utf8))
    exit(2)
}

let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
let json = try encoder.encode(snapshot)
FileHandle.standardOutput.write(json)
FileHandle.standardOutput.write(Data("\n".utf8))
