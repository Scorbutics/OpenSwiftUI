//
//  TextTransitionTests.swift
//  OpenSwiftUITests

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
import OpenSwiftUI
import Testing

private struct Label: View {
    var count: Int
    var animation: Animation
    var body: some View {
        Text("count \(count)").animation(animation, value: count)
    }
}

// The headless host runs a whole view graph: OpenAttributeGraph cannot yet.
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag))
struct TextTransitionTests {
    @Test(arguments: [
        Animation.default, .linear(duration: 0.4), .easeInOut(duration: 0.4), .spring(duration: 0.4),
        .linear(duration: 0.2).delay(0.1), .linear(duration: 0.1).repeatCount(3), .linear(duration: 0.4).speed(2),
    ])
    func aTextThatChangesInAnAnimationFadesIntoTheNew(animation: Animation) throws {
        let renderer = _HeadlessRenderer(rootView: AnyView(Label(count: 1, animation: animation)), width: 200, scale: 2)
        let still = renderer.render().items.count
        renderer.update(rootView: AnyView(Label(count: 2, animation: animation)))
        var most = 0
        for _ in 0..<6 { most = max(most, renderer.renderFrame(after: 0.016).items.count) }
        // Both texts while it lasts; changed again on the way, all three.
        #expect(most == 2 * still)
        renderer.update(rootView: AnyView(Label(count: 3, animation: animation)))
        for _ in 0..<6 { most = max(most, renderer.renderFrame(after: 0.016).items.count) }
        #expect(most == 3 * still)
        for _ in 0..<200 { _ = renderer.renderFrame(after: 0.016) }
        #expect(renderer.renderFrame(after: 0.016).items.count == still)
        #expect(renderer.nextFrameIn == nil)
    }
}
#endif
