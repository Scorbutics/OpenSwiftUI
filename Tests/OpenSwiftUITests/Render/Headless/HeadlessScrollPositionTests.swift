//
//  HeadlessScrollPositionTests.swift
//  OpenSwiftUITests

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) import OpenSwiftUI
import Testing

/// Thirty rows of 50 under a header that says the position's view: buttons ask for others.
private struct ByID: View {
    @State var shown: Int?

    var body: some View {
        VStack(spacing: 0) {
            Button("Shown \(shown.map(String.init) ?? "none")") { shown = 12 }.frame(height: 50)
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(0 ..< 30), id: \.self) { i in Text("Row \(i)").frame(maxWidth: .infinity).frame(height: 50) }
                }
                .scrollTargetLayout()
            }
            .scrollPosition(id: $shown, anchor: .top)
        }
    }
}

private struct ByPosition: View {
    @State var position: ScrollPosition
    let ask: (inout ScrollPosition) -> Void

    var body: some View {
        VStack(spacing: 0) {
            Button("Shown \(position.viewID(type: Int.self).map(String.init) ?? "none") \(position.isPositionedByUser ? "user" : "app")") { ask(&position) }
                .frame(height: 50)
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(0 ..< 30), id: \.self) { i in Text("Row \(i)").frame(maxWidth: .infinity).frame(height: 50) }
                }
                .scrollTargetLayout()
            }
            .scrollPosition($position)
        }
    }
}

/// Pages, the one shown named, and a button that puts one before them.
private struct Weeks: View {
    @State var weeks = [10]
    @State var shown: Int? = 10

    var body: some View {
        VStack(spacing: 0) {
            Button("Add") { weeks.insert(weeks[0] - 1, at: 0) }.frame(height: 50)
            ScrollView(.horizontal) {
                LazyHStack(spacing: 10) {
                    ForEach(weeks, id: \.self) { Text("Week \($0)").containerRelativeFrame(.horizontal, alignment: .leading) }
                }
                .scrollTargetLayout()
            }
            .scrollPosition(id: $shown)
        }
    }
}

/// Cards of 200 and 10 between, in a row 300 wide.
private struct Cards: View {
    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 10) {
                ForEach(0 ..< 8) { i in Text("Card \(i)").frame(width: 200, height: 500, alignment: .leading) }
            }
            .scrollTargetLayout()
        }
        .contentMargins(.horizontal, 20, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned)
    }
}

// The headless host runs a whole view graph: OpenAttributeGraph cannot yet.
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessScrollPositionTests {
    private func renderer(_ view: some View) -> _HeadlessRenderer {
        let r = _HeadlessRenderer(rootView: AnyView(view), width: 300, height: 500, scale: 1, touches: true)
        settle(r)
        return r
    }

    private func settle(_ r: _HeadlessRenderer) { for _ in 0 ..< 200 { _ = r.renderFrame(after: 0.016) } }

    private func frame(_ text: String, in r: _HeadlessRenderer) -> [CGFloat]? {
        r.renderFrame(after: 0).items.first { $0.kind == .text && $0.text == text }?.frame
    }

    private func drag(_ r: _HeadlessRenderer, by d: CGSize) {
        var t = r.currentTime
        r.touch(.began, id: 1, at: CGPoint(x: 250, y: 450), time: t)
        for i in 1 ... 13 {
            t += 0.05
            _ = r.renderFrame(after: 0.05)
            let part = CGFloat(min(i, 10)) / 10
            r.touch(.moved, id: 1, at: CGPoint(x: 250 + d.width * part, y: 450 + d.height * part), time: t)
        }
        r.touch(.ended, id: 1, at: CGPoint(x: 250 + d.width, y: 450 + d.height), time: t + 0.1)
        settle(r)
    }

    private func tapHeader(_ r: _HeadlessRenderer) {
        let t = r.currentTime
        r.touch(.began, id: 1, at: CGPoint(x: 150, y: 25), time: t)
        _ = r.renderFrame(after: 0.05)
        r.touch(.ended, id: 1, at: CGPoint(x: 150, y: 25), time: t + 0.05)
        settle(r)
    }

    @Test
    func theBindingIsToldWhereAFingerScrolls() throws {
        let r = renderer(ByID())
        #expect(frame("Shown none", in: r) != nil)
        let first = try #require(frame("Row 0", in: r))[1]
        drag(r, by: CGSize(width: 0, height: -205))
        #expect(frame("Shown 4", in: r) != nil)
        #expect(try #require(frame("Row 4", in: r))[1] == first - 5)
    }

    @Test
    func theScrollViewGoesWhereTheBindingSays() throws {
        let r = renderer(ByID())
        let first = try #require(frame("Row 0", in: r))[1]
        tapHeader(r)
        #expect(frame("Shown 12", in: r) != nil)
        #expect(try #require(frame("Row 12", in: r))[1] == first)
        let begun = renderer(ByID(shown: 7))
        #expect(try #require(frame("Row 7", in: begun))[1] == first)
    }

    /// peakfit's weeks: the week before is made once a week shows, and comes before it.
    @Test
    func thePageShownStaysWhenOneComesBeforeIt() throws {
        let r = renderer(Weeks())
        settle(r)
        #expect(frame("Week 10", in: r)?[0] == 0)
        tapHeader(r)
        #expect(frame("Week 10", in: r)?[0] == 0)
        #expect(frame("Week 9", in: r)?[0] ?? 0 < 0)
    }

    @Test
    func aPositionMovesTheContentAndIsTold() throws {
        let r = renderer(ByPosition(position: ScrollPosition(idType: Int.self)) { $0.scrollTo(y: 100) })
        let first = try #require(frame("Row 0", in: r))[1]
        tapHeader(r)
        #expect(try #require(frame("Row 2", in: r))[1] == first)
        #expect(frame("Shown none app", in: r) != nil)
        drag(r, by: CGSize(width: 0, height: -150))
        #expect(frame("Shown 5 user", in: r) != nil)
        // The same request again.
        tapHeader(r)
        #expect(try #require(frame("Row 2", in: r))[1] == first)

        let end = renderer(ByPosition(position: ScrollPosition(edge: .bottom)) { $0.scrollTo(id: 3) })
        #expect(try #require(frame("Row 21", in: end))[1] == first)
        tapHeader(end)
        #expect(frame("Shown 3 app", in: end) != nil)
    }

    @Test
    func aViewAlignedScrollViewRestsOnAView() throws {
        let r = renderer(Cards())
        let first = try #require(frame("Card 0", in: r))[0]
        #expect(first == 20)
        drag(r, by: CGSize(width: -150, height: 0))
        #expect(try #require(frame("Card 1", in: r))[0] == 20)
        drag(r, by: CGSize(width: 60, height: 0))
        #expect(try #require(frame("Card 1", in: r))[0] == 20)
    }
}
#endif
