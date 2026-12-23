//
//  HeadlessBarScrollTests.swift
//  OpenSwiftUITests

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) import OpenSwiftUI
import Testing

private struct Rows: View {
    var count = 30
    var anchor: UnitPoint?

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(0 ..< count, id: \.self) { index in
                    Text("Row \(index)")
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(index.isMultiple(of: 2) ? Color.yellow : Color.white)
                }
            }
        }
        .defaultScrollAnchor(anchor)
    }
}

/// The bars over a scroll view, as the oracle draws them (motu's TabBarProbe and ScrollEdgeProbe, capture
/// 51113133664): in a 402 × 874 window whose status bar ends at 62 and home indicator takes 34.
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessBarScrollTests {
    private func renderer<V: View>(_ view: V) -> _HeadlessRenderer {
        _HeadlessNavigation.reset()
        let r = _HeadlessRenderer(rootView: AnyView(view), width: 402, height: 874, scale: 3, touches: true)
        r.enableAccessibility()
        _ = r.render()
        return r
    }

    private func item(_ text: String, in r: _HeadlessRenderer) -> _HeadlessSnapshot.Item? {
        r.renderFrame(after: 0).items.first { $0.kind == .text && $0.text == text }
    }

    private func backdrop(in r: _HeadlessRenderer) -> _HeadlessSnapshot.Item? {
        r.renderFrame(after: 0).items.first { $0.kind == .backdrop }
    }

    /// A finger from the middle by `dy`, held still before it lifts.
    private func drag(_ r: _HeadlessRenderer, by dy: CGFloat) {
        var t = r.currentTime
        r.touch(.began, id: 1, at: CGPoint(x: 200, y: 600), time: t)
        for i in 1 ... 12 {
            t += 0.05
            _ = r.renderFrame(after: 0.05)
            r.touch(.moved, id: 1, at: CGPoint(x: 200, y: 600 + dy * min(1, CGFloat(i) / 10)), time: t)
        }
        t += 0.2
        _ = r.renderFrame(after: 0.2)
        r.touch(.ended, id: 1, at: CGPoint(x: 200, y: 600 + dy), time: t)
        _ = r.renderFrame(after: 0.1)
    }

    @Test
    func theDefaultAnchorShowsTheContentsEndAndADragStartsFromThere() throws {
        let r = renderer(Rows(anchor: .bottom))
        let last = try #require(item("Row 29", in: r)).frame[1]
        #expect(last > 700 && last < 874)
        drag(r, by: 100)
        #expect(abs(try #require(item("Row 29", in: r)).frame[1] - last - 100) < 1)
    }

    @Test
    func aScrolledLargeTitleTakesItsHeightFromTheBarThenIsInline() throws {
        let r = renderer(NavigationStack { Rows().navigationTitle("Edges") })
        let row = try #require(item("Row 5", in: r)).frame[1]
        let large = try #require(item("Edges", in: r)).frame
        #expect(backdrop(in: r) == nil)
        drag(r, by: -30)
        #expect(abs(try #require(item("Row 5", in: r)).frame[1] - row + 30) < 1)
        #expect(abs(try #require(item("Edges", in: r)).frame[1] - large[1] + 30) < 1)
        #expect(backdrop(in: r) == nil)
        drag(r, by: -170)
        #expect(abs(try #require(item("Row 5", in: r)).frame[1] - row + 200) < 1)
        let inline = try #require(item("Edges", in: r)).frame
        #expect(inline[3] < large[3])
        #expect(abs(inline[0] + inline[2] / 2 - 201) < 0.5)
        #expect(backdrop(in: r)?.frame[1] == 0)
        drag(r, by: 400)
        for _ in 0 ..< 40 { _ = r.renderFrame(after: 0.05) }
        #expect(abs(try #require(item("Row 5", in: r)).frame[1] - row) < 1)
        #expect(try #require(item("Edges", in: r)).frame == large)
        #expect(backdrop(in: r) == nil)
    }

    @Test
    func theTabBarHasABackgroundOnlyWhileContentIsUnderIt() {
        func bar(_ rows: Rows) -> Bool {
            backdrop(in: renderer(TabView { rows.tabItem { Text("Tab") } })) != nil
        }
        #expect(bar(Rows()))
        #expect(!bar(Rows(anchor: .bottom)))
        #expect(!bar(Rows(count: 3)))
    }

    @Test
    func aRowsBackgroundStaysInItsRow() throws {
        let r = renderer(TabView { Rows().tabItem { Text("Tab") } })
        #expect(r.renderFrame(after: 0).items.filter { $0.kind == .fill && $0.frame[2] == 402 && $0.frame[3] > 1 && $0.frame[3] < 800 && $0.color?.alpha == 1 }.allSatisfy { $0.frame[3] == 44 })
    }
}
#endif
