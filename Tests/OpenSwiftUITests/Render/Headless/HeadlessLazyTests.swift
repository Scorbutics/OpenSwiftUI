//
//  HeadlessLazyTests.swift
//  OpenSwiftUITests
//
//  Lazy stacks, lazy grids and lists make their views as they come near what shows.

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) import OpenSwiftUI
import Testing

private final class Made {
    var rows: Set<Int> = []
    var appeared: Set<Int> = []
}

private struct Row: View {
    var index: Int
    var made: Made

    var body: some View {
        made.rows.insert(index)
        return Text("Row \(index)").frame(minWidth: 50, maxWidth: .infinity).frame(height: 50).onAppear { made.appeared.insert(index) }
    }
}

private enum Kind: CaseIterable { case list, sections, stack, grid, adaptive }

private struct Page: View {
    var kind: Kind
    var made: Made
    var count = 1000
    var target = 600

    @State private var added = 0

    @ViewBuilder private var rows: some View {
        ForEach(0 ..< count + added, id: \.self) { Row(index: $0, made: made).id($0) }
    }

    var body: some View {
        ScrollViewReader { proxy in
            VStack(spacing: 0) {
                Button("Go") { proxy.scrollTo(target, anchor: .top) }.frame(height: 25)
                Button("Add") { added += 1 }.frame(height: 25)
                switch kind {
                case .list: List { rows }.listStyle(.plain)
                case .sections:
                    List {
                        ForEach(0 ..< count / 10, id: \.self) { section in
                            Section("Head \(section)") { ForEach(0 ..< 10, id: \.self) { Row(index: section * 10 + $0, made: made).id(section * 10 + $0) } }
                        }
                    }
                case .stack: ScrollView { LazyVStack(spacing: 0) { rows } }
                case .grid: ScrollView { LazyVGrid(columns: [GridItem(), GridItem(), GridItem()], spacing: 0) { rows } }
                case .adaptive: ScrollView { LazyVGrid(columns: [GridItem(.adaptive(minimum: 60))], spacing: 0) { rows } }
                }
            }
        }
    }
}

// The headless host runs a whole view graph: OpenAttributeGraph cannot yet.
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessLazyTests {
    private func renderer(_ view: some View) -> _HeadlessRenderer {
        let r = _HeadlessRenderer(rootView: AnyView(view), width: 300, height: 500, scale: 1, touches: true)
        settle(r)
        return r
    }

    private func settle(_ r: _HeadlessRenderer) { for _ in 0 ..< 20 { _ = r.renderFrame(after: 0.05) } }

    private func frame(_ text: String, in r: _HeadlessRenderer) -> [CGFloat]? {
        texts(in: r).first { $0.text == text }?.frame
    }

    private func texts(in r: _HeadlessRenderer) -> [(text: String, frame: [CGFloat])] {
        r.renderFrame(after: 0).items.compactMap { item in
            guard item.kind == .text, let text = item.text, item.frame[1] < 500, item.frame[1] + item.frame[3] > 0 else { return nil }
            return (text, item.frame)
        }
    }

    private func press(_ text: String, in r: _HeadlessRenderer) throws {
        let f = try #require(frame(text, in: r))
        let point = CGPoint(x: f[0] + f[2] / 2, y: f[1] + f[3] / 2), t = r.currentTime
        r.touch(.began, id: 1, at: point, time: t)
        _ = r.renderFrame(after: 0.05)
        r.touch(.ended, id: 1, at: point, time: t + 0.05)
        settle(r)
    }

    @Test(arguments: Kind.allCases)
    fileprivate func onlyWhatIsNearIsMade(_ kind: Kind) {
        let made = Made(), r = renderer(Page(kind: kind, made: made))
        #expect(made.rows.count >= 5 && made.rows.count <= 4 * 18, "\(made.rows.count) made")
        #expect(made.rows == Set(0 ..< made.rows.count))
        #expect(made.appeared == made.rows)
        #expect(frame("Row 0", in: r) != nil)
    }

    /// A stack's and a grid's appear a screen before they show, a list's as they show (motu's Lazies, run 52074881285).
    @Test func aStackIsMadeAScreenAhead() {
        func made(_ kind: Kind) -> Int { let made = Made(); _ = renderer(Page(kind: kind, made: made)); return made.appeared.count }
        #expect(made(.stack) == 18)
        #expect(made(.grid) == 54)
        #expect(made(.list) == 7)
    }

    /// What shows is full to its end, as if all were made.
    @Test(arguments: Kind.allCases)
    fileprivate func whatShowsIsFull(_ kind: Kind) throws {
        let r = renderer(Page(kind: kind, made: Made())), all = renderer(Page(kind: kind, made: Made(), count: 60))
        #expect(texts(in: r).map { "\($0.text) \($0.frame)" } == texts(in: all).map { "\($0.text) \($0.frame)" })
    }

    @Test(arguments: Kind.allCases)
    fileprivate func aViewNotMadeYetIsScrolledTo(_ kind: Kind) throws {
        let made = Made(), r = renderer(Page(kind: kind, made: made))
        try press("Go", in: r)
        let row = try #require(frame("Row 600", in: r))
        #expect(row[1] >= 50 && row[1] < 110, "\(row)")
        #expect(made.rows.count < 750, "\(made.rows.count) made")
    }

    @Test(arguments: [Kind.list, .stack, .grid])
    fileprivate func aFlingMakesMore(_ kind: Kind) throws {
        let made = Made(), r = renderer(Page(kind: kind, made: made)), before = made.rows.count
        var t = r.currentTime
        r.touch(.began, id: 1, at: CGPoint(x: 150, y: 450), time: t)
        for step in 1 ... 10 {
            t += 0.016
            _ = r.renderFrame(after: 0.016)
            r.touch(.moved, id: 1, at: CGPoint(x: 150, y: 450 - 30 * CGFloat(step)), time: t)
        }
        r.touch(.ended, id: 1, at: CGPoint(x: 150, y: 150), time: t)
        settle(r)
        #expect(made.rows.count > before && made.rows.count < 400, "\(before), then \(made.rows.count)")
        // A stack in the middle of its views shows a view at each place.
        let ys = texts(in: r).filter { $0.text.hasPrefix("Row") }.map { $0.frame[1] }
        #expect(Set(ys).count >= 8, "\(ys)")
    }

    /// The end is where the last view is.
    @Test func theEndIsTheLastView() {
        struct AtEnd: View {
            var made: Made
            var body: some View {
                ScrollView { LazyVStack(spacing: 0) { ForEach(0 ..< 100, id: \.self) { Row(index: $0, made: made) } } }.defaultScrollAnchor(.bottom)
            }
        }
        let r = renderer(AtEnd(made: Made()))
        #expect((frame("Row 99", in: r)?[1]).map { $0 > 450 && $0 < 500 } == true)
    }

    /// With nothing that scrolls around, all of them are there.
    @Test func outsideAScrollViewAllAreMade() {
        let made = Made()
        _ = renderer(LazyVStack(spacing: 0) { ForEach(0 ..< 30, id: \.self) { Row(index: $0, made: made) } })
        #expect(made.rows.count == 30)
    }

    /// Views written out, not data, are made together; the stack is then as long as they are.
    @Test func aFixedContentIsAsLongAsItsViews() throws {
        let r = renderer(ScrollView { VStack(spacing: 0) {
            LazyVStack(spacing: 0) { ForEach(0 ..< 1, id: \.self) { _ in Text("One").frame(height: 50) }; Text("Two").frame(height: 50); Text("Three").frame(height: 50) }
            Text("After").frame(height: 50)
        } })
        #expect(try #require(frame("After", in: r))[1] - (try #require(frame("Three", in: r))[1]) == 51)
    }
}
#endif
