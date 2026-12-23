//
//  HeadlessBackgroundPublishTests.swift
//  OpenSwiftUITests

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) import OpenSwiftUI
import Testing

private final class Model: ObservableObject, @unchecked Sendable {
    @Published var count = 0
}

private struct Counted: View {
    @ObservedObject var model: Model

    var body: some View { Text("Count \(model.count)") }
}

/// An app that publishes from a background thread, as many do from a download's completion: iOS warns, and
/// shows the change.
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessBackgroundPublishTests {
    @Test
    func aChangePublishedFromAnotherThreadIsShownWhileFramesAreDrawn() async throws {
        let model = Model()
        let renderer = _HeadlessRenderer(rootView: AnyView(Counted(model: model)), width: 200, height: 200, scale: 1)
        renderer.enableAccessibility()
        _ = renderer.render()
        let publishing = Task.detached { for i in 1 ... 200 { model.count = i } }
        for _ in 0 ..< 50 {
            _ = renderer.renderFrame(after: 0.01)
            try await Task.sleep(nanoseconds: 1_000_000)
        }
        await publishing.value
        try await Task.sleep(nanoseconds: 50_000_000)
        _ = renderer.renderFrame(after: 0.01)
        #expect(renderer.accessibilityNodes().contains { $0.label == "Count 200" })
    }
}
#endif
