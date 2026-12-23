//
//  HeadlessCullingTests.swift
//  OpenSwiftUITests

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) import OpenSwiftUI
import Testing

private struct LongList: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(0 ..< 100, id: \.self) { index in
                    Text("Row \(index)").frame(height: 44)
                }
            }
        }
    }
}

private struct ShadowJustBelow: View {
    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: 205)
            Circle()
                .fill(Color.blue)
                .frame(width: 40, height: 40)
                .shadow(radius: 10)
        }
        .frame(height: 200, alignment: .top)
    }
}

// The headless host runs a whole view graph: OpenAttributeGraph cannot yet.
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag))
struct HeadlessCullingTests {
    private func texts(_ snapshot: _HeadlessSnapshot) -> [String] {
        snapshot.items.filter { $0.kind == .text }.compactMap(\.text)
    }

    @Test
    func offByDefaultEveryRowIsDrawn() {
        let renderer = _HeadlessRenderer(rootView: AnyView(LongList()), width: 200, height: 400, scale: 2)
        #expect(!renderer.cullsToBounds)
        #expect(texts(renderer.render()).count == 100)
    }

    @Test
    func culledOnlyTheRowsTheScrollViewShowsAreDrawn() {
        let full = _HeadlessRenderer(rootView: AnyView(LongList()), width: 200, height: 400, scale: 2)
        let culled = _HeadlessRenderer(rootView: AnyView(LongList()), width: 200, height: 400, scale: 2)
        culled.cullsToBounds = true
        let all = texts(full.render())
        let shown = texts(culled.render())
        // 400 points of 44-point rows: the tenth row starts at 396, but its text, centred in the row,
        // starts below 400. Nine texts show, the first nine, in order.
        #expect(shown == Array(all.prefix(9)))
    }

    @Test
    func aShadowWhoseBlurReachesIntoViewIsKept() {
        let renderer = _HeadlessRenderer(rootView: AnyView(ShadowJustBelow()), width: 200, height: 200, scale: 2)
        renderer.cullsToBounds = true
        let items = renderer.render().items
        // The circle is 5 points below the bottom, but its shadow's blur (3 radii) reaches 25 points
        // into view: the circle and its shadow are kept.
        #expect(items.contains { $0.shadow != nil })
    }
}
#endif
