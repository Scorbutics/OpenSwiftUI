//
//  HeadlessNavigationPushTests.swift
//  OpenSwiftUITests

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) import OpenSwiftUI
import Testing

private final class Counter: ObservableObject {
    @Published var count = 0
}

private struct Home: View {
    @StateObject private var counter = Counter()

    var body: some View {
        NavigationView {
            VStack {
                Text("Count \(counter.count)")
                Button("Add") { counter.count += 1 }
                NavigationLink(destination: Details()) { Text("Open") }
            }
            .navigationBarHidden(true)
        }
    }
}

private struct Details: View {
    @Environment(\.presentationMode) private var presentationMode

    var body: some View {
        VStack {
            Text("Details")
            Button("Close") { presentationMode.wrappedValue.dismiss() }
        }
    }
}

// The headless host runs a whole view graph: OpenAttributeGraph cannot yet.
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessNavigationPushTests {
    private func renderer<V: View>(_ view: V) -> _HeadlessRenderer {
        _HeadlessNavigation.reset()
        let renderer = _HeadlessRenderer(rootView: AnyView(view), width: 390, height: 844, scale: 1)
        renderer.enableAccessibility()
        _ = renderer.render()
        return renderer
    }

    /// Every label read on screen, in reading order.
    private func labels(_ renderer: _HeadlessRenderer) -> [String] {
        _ = renderer.render()
        return renderer.accessibilityNodes().compactMap(\.label).filter { !$0.isEmpty }
    }

    private func press(_ label: String, in renderer: _HeadlessRenderer) {
        guard let id = renderer.accessibilityNodes().first(where: { $0.label == label && $0.actionable })?.id else {
            Issue.record("no \(label) to press in \(labels(renderer))")
            return
        }
        #expect(renderer.performAccessibilityAction(on: id))
        _ = renderer.renderFrame(after: 0.5)
    }

    @Test
    func aLinkPushesItsDestinationInPlaceOfTheRoot() {
        let r = renderer(Home())
        #expect(labels(r).contains("Open"))
        press("Open", in: r)
        let shown = labels(r)
        #expect(shown.contains("Details"))
        #expect(!shown.contains("Open"))
    }

    @Test
    func aPushedViewDismissedIsPoppedAndTheRootKeepsItsState() {
        let r = renderer(Home())
        press("Add", in: r)
        #expect(labels(r).contains("Count 1"))
        press("Open", in: r)
        press("Close", in: r)
        let shown = labels(r)
        #expect(!shown.contains("Details"))
        #expect(shown.contains("Count 1"))
    }

    @Test
    func aPushedViewsBarLeadsWithABackButtonThatPops() {
        let r = renderer(NavigationStack {
            NavigationLink("Open") { Text("Details") }
                .navigationTitle("Dogs")
        })
        press("Open", in: r)
        // The back button reads the title of the level under it.
        #expect(labels(r).contains { $0.contains("Dogs") })
        #expect(!labels(r).contains("Open"))
        press(labels(r).first { $0.contains("Dogs") } ?? "Dogs", in: r)
        #expect(labels(r).contains("Open"))
    }

    @Test
    func theSystemBackPopsTheLastPush() {
        let r = renderer(Home())
        #expect(!_HeadlessNavigation.back())
        press("Open", in: r)
        #expect(_HeadlessNavigation.back())
        _ = r.renderFrame(after: 0.5)
        #expect(labels(r).contains("Open"))
        #expect(!_HeadlessNavigation.back())
    }
}
#endif
