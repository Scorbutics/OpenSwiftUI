//
//  HeadlessPinnedTests.swift
//  OpenSwiftUITests
//
//  A section's header stays at its scroll view's edge while its rows go by, and goes with the last of them (motu's
//  Pins, ios-apps run 52916160210: sections 270 long, a header of 30 and six rows of 40).

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) import OpenSwiftUI
import Testing

/// The same rows under a large title or a small one, and a button that scrolls them.
private struct Titled: View {
    var isLarge: Bool
    @State private var position = ScrollPosition()

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                    ForEach(0 ..< 5) { s in
                        Section { ForEach(0 ..< 6) { Text("row \(s).\($0)").frame(maxWidth: .infinity, minHeight: 40) } } header: {
                            Button("Go") { position.scrollTo(y: 100) }.frame(height: 30)
                        }
                    }
                }
            }
            .scrollPosition($position)
            .navigationTitle("Pins")
            .navigationBarTitleDisplayMode(isLarge ? .large : .inline)
        }
    }
}

private enum Kind { case headers, footers, both, padded, grid, sideways, touched, loose, plain, grouped }

private struct Page: View {
    var kind: Kind
    var to: CGFloat
    @State private var position = ScrollPosition()
    @State private var said = "nothing"

    var body: some View {
        VStack(spacing: 0) {
            Button("Go") { if kind == .sideways { position.scrollTo(x: to) } else { position.scrollTo(y: to) } }.frame(height: 25)
            Text("Said \(said)").frame(height: 25)
            content
        }
    }

    @ViewBuilder private var content: some View {
        switch kind {
        case .headers: scroll { LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) { sections() } }
        case .footers: scroll { LazyVStack(spacing: 0, pinnedViews: [.sectionFooters]) { sections(footer: true) } }
        case .both: scroll { LazyVStack(spacing: 8, pinnedViews: [.sectionHeaders, .sectionFooters]) { sections(footer: true) } }
        case .padded:
            scroll {
                Text("above").frame(height: 60)
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: .sectionHeaders) { sections() }.padding(20)
            }
        case .grid: scroll { LazyVGrid(columns: [GridItem(), GridItem()], spacing: 0, pinnedViews: [.sectionHeaders]) { sections() } }
        case .sideways:
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                    ForEach(0 ..< 5) { s in
                        Section { ForEach(0 ..< 6) { r in Text("\(s).\(r)").frame(width: 40) } } header: { Text("h\(s)").frame(width: 30) }
                    }
                }
            }
            .scrollPosition($position)
        case .touched:
            scroll {
                LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                    ForEach(0 ..< 5) { s in
                        Section { ForEach(0 ..< 6) { r in Button("row \(s).\(r)") { said = "row" }.frame(maxWidth: .infinity, minHeight: 40).contentShape(Rectangle()) } }
                        header: { Button("head \(s)") { said = "head \(s)" }.frame(maxWidth: .infinity, minHeight: 30).background(.yellow) }
                    }
                }
            }
        case .loose: LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) { sections() }.frame(height: 300, alignment: .top).offset(y: -50)
        case .plain: list.listStyle(.plain)
        case .grouped: list.listStyle(.grouped)
        }
    }

    private var list: some View {
        List { ForEach(0 ..< 5) { s in Section("Head \(s)") { ForEach(0 ..< 6) { Text("row \(s).\($0)") } } } }.scrollPosition($position)
    }

    private func scroll(@ViewBuilder _ inside: () -> some View) -> some View { ScrollView { inside() }.scrollPosition($position) }

    private func sections(footer: Bool = false) -> some View {
        ForEach(0 ..< 5) { s in
            Section { ForEach(0 ..< 6) { Text("row \(s).\($0)").frame(maxWidth: .infinity, minHeight: 40) } } header: {
                Text("head \(s)").frame(maxWidth: .infinity, minHeight: 30)
            } footer: {
                if footer { Text("foot \(s)").frame(maxWidth: .infinity, minHeight: 30) }
            }
        }
    }
}

// The headless host runs a whole view graph: OpenAttributeGraph cannot yet.
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessPinnedTests {
    private func renderer(_ kind: Kind, at offset: CGFloat) throws -> _HeadlessRenderer {
        let r = _HeadlessRenderer(rootView: AnyView(Page(kind: kind, to: offset)), width: 402, height: 650, scale: 3, touches: true)
        settle(r)
        if offset > 0 { try press("Go", in: r) }
        return r
    }

    private func settle(_ r: _HeadlessRenderer) { for _ in 0 ..< 20 { _ = r.renderFrame(after: 0.05) } }

    private func press(_ text: String, in r: _HeadlessRenderer) throws {
        let item = try #require(r.renderFrame(after: 0).items.first { $0.text == text })
        let point = CGPoint(x: item.frame[0] + item.frame[2] / 2, y: item.frame[1] + item.frame[3] / 2), t = r.currentTime
        r.touch(.began, id: 1, at: point, time: t)
        _ = r.renderFrame(after: 0.05)
        r.touch(.ended, id: 1, at: point, time: t + 0.05)
        settle(r)
    }

    /// Where the middle of a text is in what the scroll view shows, across or down.
    private func middle(_ text: String, in r: _HeadlessRenderer, across: Bool = false) -> CGFloat {
        guard let f = r.renderFrame(after: 0).items.first(where: { $0.text == text })?.frame else { return .nan }
        return across ? f[0] + f[2] / 2 : f[1] + f[3] / 2 - 50
    }

    private func isNear(_ a: CGFloat, _ b: CGFloat) -> Bool { abs(a - b) < 1 }

    /// Held at the top; then its section's end pushes it out, and the next is there.
    @Test(arguments: [(0, 15, 285), (100, 15, 185), (255, 0, 30), (400, -145, 15)] as [(CGFloat, CGFloat, CGFloat)])
    func aStacksHeaderIsHeldUntilItsSectionEnds(_ at: CGFloat, _ first: CGFloat, _ second: CGFloat) throws {
        let r = try renderer(.headers, at: at)
        // (At 400 the second's own place is 130 above the top.)
        #expect(isNear(middle("head 0", in: r), first), "\(middle("head 0", in: r))")
        #expect(isNear(middle("head 1", in: r), second), "\(middle("head 1", in: r))")
        #expect(isNear(middle("row 1.0", in: r), 320 - at), "\(middle("row 1.0", in: r))")
    }

    /// With a footer held too, the header goes with the last row, before the footer and the space over it.
    @Test func aHeaderIsNotPushedOverItsFooter() throws {
        let r = try renderer(.both, at: 400)
        #expect(isNear(middle("head 0", in: r), 288 - 400 + 15), "\(middle("head 0", in: r))")
        #expect(isNear(middle("foot 0", in: r), 326 - 400 + 15), "\(middle("foot 0", in: r))")
    }

    /// A footer is at the end while its section's rows are.
    @Test func aFooterIsHeldAtTheEnd() throws {
        let r = try renderer(.footers, at: 0)
        #expect(isNear(middle("foot 1", in: r), 585), "\(middle("foot 1", in: r))")
        #expect(isNear(middle("foot 0", in: r), 285), "\(middle("foot 0", in: r))")
    }

    @Test func aGridsAndAPaddedStacksHeadersAreHeld() throws {
        #expect(isNear(middle("head 0", in: try renderer(.grid, at: 100)), 15))
        #expect(isNear(middle("head 0", in: try renderer(.grid, at: 135)), 0))
        let padded = try renderer(.padded, at: 255)
        #expect(isNear(middle("head 0", in: padded), 15), "\(middle("head 0", in: padded))")
    }

    @Test func aRowsHeaderIsHeldSideways() throws {
        #expect(isNear(middle("h0", in: try renderer(.sideways, at: 100), across: true), 15))
        #expect(isNear(middle("h0", in: try renderer(.sideways, at: 255), across: true), 0))
    }

    /// Where it is held, a finger touches the header, not the row under it.
    @Test func aHeldHeaderIsTouched() throws {
        let r = try renderer(.touched, at: 100)
        try press("head 0", in: r)
        #expect(r.renderFrame(after: 0).items.contains { $0.text == "Said head 0" })
    }

    /// A place is counted from under the small bar, whatever the title was (run 52920385358, "under a bar 100").
    @Test func aPlaceIsUnderTheSmallBar() throws {
        func scrolled(_ isLarge: Bool) throws -> [CGFloat] {
            let r = _HeadlessRenderer(rootView: AnyView(Titled(isLarge: isLarge)), width: 402, height: 650, scale: 3, touches: true)
            settle(r)
            try press("Go", in: r)
            return [middle("Go", in: r), middle("row 0.2", in: r)]
        }
        let large = try scrolled(true), small = try scrolled(false)
        #expect(zip(large, small).allSatisfy(isNear) && large[0] < large[1], "\(large) \(small)")
    }

    /// Nothing scrolls around it: nothing holds it.
    @Test func withoutAScrollViewNothingIsHeld() throws {
        let r = try renderer(.loose, at: 0)
        #expect(isNear(middle("row 0.0", in: r) - middle("head 0", in: r), 35))
    }

    /// A plain list's; not a grouped one's.
    @Test func aPlainListsHeaderIsHeld() throws {
        func dragged(_ kind: Kind, by distance: CGFloat, isFlicked: Bool = false) throws -> _HeadlessRenderer {
            let r = try renderer(kind, at: 0), t = r.currentTime
            r.touch(.began, id: 1, at: CGPoint(x: 200, y: 500), time: t)
            for step in 1 ... 20 {
                _ = r.renderFrame(after: 0.05)
                r.touch(.moved, id: 1, at: CGPoint(x: 200, y: 500 - distance / 20 * CGFloat(step)), time: t + 0.05 * Double(step))
            }
            if isFlicked { return r }
            for _ in 0 ..< 10 {
                _ = r.renderFrame(after: 0.05)
                r.touch(.moved, id: 1, at: CGPoint(x: 200, y: 500 - distance), time: r.currentTime)
            }
            r.touch(.ended, id: 1, at: CGPoint(x: 200, y: 500 - distance), time: r.currentTime)
            settle(r)
            return r
        }
        func headers(_ kind: Kind) throws -> [CGFloat] {
            let r = try dragged(kind, by: 200)
            return ["Head 0", "HEAD 0", "row 0.5"].map { middle($0, in: r) }.filter { !$0.isNaN }
        }
        let plain = try headers(.plain), grouped = try headers(.grouped)
        #expect(plain.count == 2 && isNear(plain[0], 13), "\(plain)")
        // Its rows gone, the next header under it: still there (run 52920385358, "a little 4").
        let r = try dragged(.plain, by: 326)
        #expect(isNear(middle("Head 0", in: r), 13) && isNear(middle("Head 1", in: r), 21), "\(middle("Head 0", in: r)) \(middle("Head 1", in: r))")
        #expect(grouped.count == 2 && grouped[0] < -50, "\(grouped)")
        // Held in each frame of a flick too, not where it will end.
        let flicked = try dragged(.plain, by: 200, isFlicked: true)
        flicked.touch(.ended, id: 1, at: CGPoint(x: 200, y: 300), time: flicked.currentTime)
        var moved: Set<CGFloat> = []
        for _ in 0 ..< 40 {
            _ = flicked.renderFrame(after: 0.05)
            let first = middle("Head 0", in: flicked), next = middle("Head 1", in: flicked)
            moved.insert(middle("row 1.5", in: flicked).rounded())
            #expect(next > 13.5 ? isNear(first, 13) : isNear(next, 13), "\(first) \(next)")
        }
        #expect(moved.count > 5, "\(moved)")
    }
}
#endif
