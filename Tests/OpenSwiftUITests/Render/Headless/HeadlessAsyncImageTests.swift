//
//  HeadlessAsyncImageTests.swift
//  OpenSwiftUITests

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) import OpenSwiftUI
import Testing

/// An image loaded from a URL (a file's here): its placeholder, then the picture, or the error.
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessAsyncImageTests {
    /// A 1 by 1 PNG.
    private static let png = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=="

    private func shown(_ url: URL) async throws -> [String] {
        let view = AsyncImage(url: url) { phase in
            switch phase {
            case .empty: Text("loading")
            case .success: Text("loaded")
            case .failure: Text("failed")
            }
        }
        let renderer = _HeadlessRenderer(rootView: AnyView(view), width: 200, height: 200, scale: 1)
        renderer.enableAccessibility()
        var seen: [String] = []
        for _ in 0 ..< 100 {
            _ = renderer.renderFrame(after: 0.02)
            let label = renderer.accessibilityNodes().compactMap(\.label).first { !$0.isEmpty }
            if let label, seen.last != label { seen.append(label) }
            if seen.last == "loaded" || seen.last == "failed" { break }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        return seen
    }

    @Test
    func aPictureIsLoadedThenShown() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).png")
        try #require(Data(base64Encoded: Self.png)).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        #expect(try await shown(file) == ["loading", "loaded"])
    }

    @Test
    func whatIsNotAPictureFails() async throws {
        #expect(try await shown(URL(fileURLWithPath: "/nowhere/at/all.png")) == ["loading", "failed"])
    }
}
#endif
