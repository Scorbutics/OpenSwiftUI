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

/// Its body reads nothing of the model: only the geometry reader's content does.
private struct ReadWithin: View {
    @StateObject private var model = Model()

    var body: some View {
        GeometryReader { _ in
            VStack {
                Text("Count \(model.count)")
                Button("Add") { model.count += 1 }
            }
        }
    }
}

/// An app that publishes from a background thread, as many do from a download's completion: iOS warns, and
/// shows the change.
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessBackgroundPublishTests {
    @Test
    func aChangeReadOnlyInAGeometryReadersContentIsShown() throws {
        let renderer = _HeadlessRenderer(rootView: AnyView(ReadWithin()), width: 200, height: 200, scale: 1)
        renderer.enableAccessibility()
        for count in 1 ... 3 {
            _ = renderer.render()
            let add = try #require(renderer.accessibilityNodes().first { $0.label == "Add" }?.id)
            #expect(renderer.performAccessibilityAction(on: add))
            _ = renderer.render()
            #expect(renderer.accessibilityNodes().contains { $0.label == "Count \(count)" })
        }
    }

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
