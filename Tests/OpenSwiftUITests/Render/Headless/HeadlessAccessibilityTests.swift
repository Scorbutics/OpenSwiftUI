//
//  HeadlessAccessibilityTests.swift
//  OpenSwiftUITests

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) import OpenSwiftUI
import Testing

// The headless host runs a whole view graph: OpenAttributeGraph cannot yet.
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag))
struct HeadlessAccessibilityTests {
    private func renderer<V: View>(_ view: V, width: CGFloat = 200) -> _HeadlessRenderer {
        let renderer = _HeadlessRenderer(rootView: AnyView(view), width: width, scale: 2)
        renderer.enableAccessibility()
        _ = renderer.render()
        return renderer
    }

    @Test
    func textAndButtonsAreFramedNodes() throws {
        let nodes = renderer(VStack(spacing: 0) {
            Text("Title")
            Text("Hi").accessibilityLabel("Greeting")
            Button("Go") {}
        }).accessibilityNodes()
        #expect(nodes.map(\.label) == ["Title", "Greeting", "Go"])
        #expect(nodes[0].traits == ["staticText"])
        #expect(nodes[2].traits.contains("button"))
        #expect(nodes.map(\.actionable) == [false, false, true])
        let frames = try nodes.map { try #require($0.frame) }
        // Stacked top down, each below the last.
        #expect(frames[0][1] == 0)
        #expect(frames[1][1] == frames[0][1] + frames[0][3])
        #expect(frames[2][1] == frames[1][1] + frames[1][3])
        #expect(frames.allSatisfy { $0[2] > 0 && $0[3] > 0 })
    }

    @Test
    func anActionTapsTheButton() throws {
        struct Counter: View {
            @State var count = 0
            var body: some View {
                VStack {
                    Text("Count \(count)")
                    Button("Add") { count += 1 }
                }
            }
        }
        let renderer = renderer(Counter())
        let add = try #require(renderer.accessibilityNodes().first { $0.label == "Add" })
        #expect(renderer.performAccessibilityAction(on: add.id))
        _ = renderer.render()
        #expect(renderer.accessibilityNodes().first?.label == "Count 1")
        let text = try #require(renderer.accessibilityNodes().first)
        #expect(!renderer.performAccessibilityAction(on: text.id))
    }

    @Test
    func selectedIsATrait() {
        let nodes = renderer(HStack {
            Button("One") {}.accessibilityAddTraits(.isSelected)
            Button("Two") {}
        }).accessibilityNodes()
        #expect(nodes.map { $0.traits.contains("selected") } == [true, false])
    }

    @Test
    func noNodesUnlessEnabled() {
        let renderer = _HeadlessRenderer(rootView: AnyView(Text("Hi")), width: 100)
        _ = renderer.render()
        #expect(renderer.accessibilityNodes().isEmpty)
    }
}
#endif
