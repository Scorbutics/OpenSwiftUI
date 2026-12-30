//
//  HeadlessScrollTests.swift
//  OpenSwiftUITests

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) import OpenSwiftUI
import Testing

@MainActor
private final class Pressed {
    static var rows: [Int] = []
}

private struct Rows: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(0 ..< 30) { i in
                    Button { MainActor.assumeIsolated { Pressed.rows.append(i) } } label: {
                        Text("Row \(i)").frame(maxWidth: .infinity).frame(height: 50)
                    }
                }
            }
        }
    }
}

/// Three pages the height of the window, or one row inset by content margins.
private struct Pages: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(0 ..< 3) { i in Text("Row \(i)").frame(maxWidth: .infinity).frame(height: 500) }
            }
        }
        .scrollTargetBehavior(.paging)
    }
}

// The headless host runs a whole view graph: OpenAttributeGraph cannot yet.
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessScrollTests {
    private func renderer() -> _HeadlessRenderer {
        let r = _HeadlessRenderer(rootView: AnyView(Rows()), width: 300, height: 500, scale: 1, touches: true)
        r.enableAccessibility()
        _ = r.render()
        return r
    }

    /// The top of the row's text, or nil when it is not drawn.
    private func top(of row: Int, in r: _HeadlessRenderer) -> CGFloat? {
        r.renderFrame(after: 0).items.first { $0.kind == .text && $0.text == "Row \(row)" }?.frame[1]
    }

    /// A finger from `y` to `y + dy`, ten moves `step` seconds apart, then held still before it lifts
    /// when `hold`.
    private func drag(_ r: _HeadlessRenderer, from y: CGFloat, by dy: CGFloat, step: Double = 0.05, hold: Bool = true) {
        var t = r.currentTime
        r.touch(.began, id: 1, at: CGPoint(x: 150, y: y), time: t)
        for i in 1 ... 10 {
            t += step
            _ = r.renderFrame(after: step)
            r.touch(.moved, id: 1, at: CGPoint(x: 150, y: y + dy * CGFloat(i) / 10), time: t)
        }
        if hold {
            for _ in 0 ..< 3 {
                t += 0.1
                _ = r.renderFrame(after: 0.1)
                r.touch(.moved, id: 1, at: CGPoint(x: 150, y: y + dy), time: t)
            }
        }
        t += 0.016
        _ = r.renderFrame(after: 0.016)
        r.touch(.ended, id: 1, at: CGPoint(x: 150, y: y + dy), time: t)
        _ = r.renderFrame(after: 0.016)
    }

    /// As documented, a paging scroll view comes to rest on a multiple of its own size.
    @Test
    func aPagingScrollViewRestsOnAPage() throws {
        let r = _HeadlessRenderer(rootView: AnyView(Pages()), width: 300, height: 500, scale: 1, touches: true)
        _ = r.render()
        let first = try #require(top(of: 0, in: r))
        // (The finger is on nothing drawn: the row's text is far above it.)
        drag(r, from: 400, by: -100)
        #expect(top(of: 0, in: r) != first)
        for _ in 0 ..< 360 { _ = r.renderFrame(after: 0.016) }
        #expect(top(of: 0, in: r) == first)
        drag(r, from: 450, by: -300, step: 0.01, hold: false)
        for _ in 0 ..< 360 { _ = r.renderFrame(after: 0.016) }
        #expect(top(of: 1, in: r) == first)
    }

    @Test
    func contentMarginsInsetWhatIsScrolled() throws {
        func text(_ view: some View) throws -> [CGFloat] {
            let r = _HeadlessRenderer(rootView: AnyView(view), width: 300, height: 500, scale: 1)
            return try #require(r.render().items.first { $0.text == "Row" }).frame
        }
        let row = ScrollView { Text("Row").frame(maxWidth: .infinity, alignment: .leading) }
        let plain = try text(row), inset = try text(row.contentMargins(20, for: .scrollContent))
        #expect(inset[0] == plain[0] + 20 && inset[1] == plain[1] + 20)
        // Margins for the indicators alone leave the content where it is.
        #expect(try text(row.contentMargins(20, for: .scrollIndicators)) == plain)
    }

    @Test
    func aDragMovesTheContentWithTheFinger() throws {
        let r = renderer()
        let before = try #require(top(of: 5, in: r))
        drag(r, from: 400, by: -200)
        let after = try #require(top(of: 5, in: r))
        #expect(abs(after - (before - 200)) < 1)
    }

    /// motu's recordings of Night and WeatherWithWidgets (run 52649427181): held 0.4 s, then 400 points, the content moves 390.
    @Test
    func aFingerThatRestedScrollsFromItsTenthPoint() throws {
        let r = renderer()
        let before = try #require(top(of: 5, in: r))
        var t = r.currentTime
        r.touch(.began, id: 1, at: CGPoint(x: 150, y: 400), time: t)
        t += 0.4
        _ = r.renderFrame(after: 0.4)
        for y in stride(from: 380.0, through: 200, by: -20) {
            t += 0.05
            _ = r.renderFrame(after: 0.05)
            r.touch(.moved, id: 1, at: CGPoint(x: 150, y: y), time: t)
        }
        #expect(try #require(top(of: 5, in: r)) == before - 190)
    }

    @Test
    func aFlingCarriesTheContentOnAndItComesToRest() throws {
        let r = renderer()
        let before = try #require(top(of: 5, in: r))
        drag(r, from: 400, by: -150, step: 0.01, hold: false)
        let lifted = try #require(top(of: 5, in: r))
        // At 0.998 of its velocity left each millisecond, a fling of a few thousand points a second
        // moves on for about four seconds, until it is slower than a point a second.
        for _ in 0 ..< 360 { _ = r.renderFrame(after: 0.016) }
        let rested = try #require(top(of: 5, in: r))
        #expect(lifted < before - 140)
        #expect(rested < lifted - 50)
        _ = r.renderFrame(after: 0.5)
        #expect(top(of: 5, in: r) == rested)
    }

    @Test
    func theContentStaysInsideItsBounds() throws {
        let r = renderer()
        let first = try #require(top(of: 0, in: r))
        // Pulled past an edge, it comes back to it.
        drag(r, from: 100, by: 300)
        for _ in 0 ..< 120 { _ = r.renderFrame(after: 0.016) }
        #expect(top(of: 0, in: r) == first)
        for _ in 0 ..< 4 {
            drag(r, from: 450, by: -400)
            for _ in 0 ..< 120 { _ = r.renderFrame(after: 0.016) }
        }
        // 30 rows of 50 in 500: scrolled at most 1000, the last row's bottom at the bottom.
        let last = try #require(top(of: 29, in: r))
        #expect(abs(last - (first + 29 * 50 - 1000)) < 1)
    }

    /// The oracle's content lifted still 156 points past its top edge (motu's ScrollMotionProbe, capture
    /// 50748798611, drag 1): how far past it it still is, as a fraction of where it was lifted, 33, 67,
    /// 100, 150, 200, 300 and 400 ms after it starts back.
    static let oracleBounce: [(time: Double, past: CGFloat)] = [
        (0.033, 0.719), (0.067, 0.515), (0.1, 0.374), (0.15, 0.228), (0.2, 0.14), (0.3, 0.053), (0.4, 0.019),
    ]

    @Test
    func contentPulledPastAnEdgeFollowsTheFingerLessAndComesBackAsTheOraclesDoes() throws {
        let r = renderer()
        let first = try #require(top(of: 0, in: r))
        // Pulled down 200 points from its top edge, then held still: it moved less than the finger.
        drag(r, from: 100, by: 200)
        let lifted = try #require(top(of: 0, in: r)) - first
        #expect(lifted > 20 && lifted < 150, "lifted \(lifted) past the edge")
        // Its start: from the first frame it moved, and how far, on the bounce (from a still finger,
        // e^(−ωt)), as the oracle's start was found.
        while (try #require(top(of: 0, in: r))) - first == lifted, r.currentTime < 10 {
            _ = r.renderFrame(after: 0.001)
        }
        let moved = (try #require(top(of: 0, in: r)) - first) / lifted
        let began = r.currentTime + log(Double(moved)) / 10.07
        for (time, past) in Self.oracleBounce {
            _ = r.renderFrame(after: began + time - r.currentTime)
            let now = (try #require(top(of: 0, in: r)) - first) / lifted
            #expect(abs(now - past) < 0.03, "past the edge at \(time) s: \(now), the oracle's \(past)")
        }
        for _ in 0 ..< 60 { _ = r.renderFrame(after: 0.016) }
        #expect(top(of: 0, in: r) == first)
    }

    /// The oracle's finger pulling a 600-point-high scroll view down past its top edge, and how far the
    /// content went past it (motu's ScrollMotionProbe, capture 50755749498, drag 1).
    static let oracleBand: [(finger: CGFloat, past: CGFloat)] = [
        (10, 5.33), (50, 26.33), (90, 45.67), (150, 72.67), (210, 97), (290, 126),
    ]

    @Test
    func aFingerPastAnEdgeMovesTheContentAsTheOraclesBands() throws {
        // The band is in the viewport's lengths: the oracle's 600 points are this one's 500.
        let scale: CGFloat = 500.0 / 600.0
        for (finger, past) in Self.oracleBand {
            let r = renderer()
            let first = try #require(top(of: 0, in: r))
            var t = r.currentTime
            r.touch(.began, id: 1, at: CGPoint(x: 150, y: 100), time: t)
            for i in 1 ... 10 {
                t += 0.05
                _ = r.renderFrame(after: 0.05)
                r.touch(.moved, id: 1, at: CGPoint(x: 150, y: 100 + finger * scale * CGFloat(i) / 10), time: t)
            }
            _ = r.renderFrame(after: 0.05)
            let lifted = try #require(top(of: 0, in: r)) - first
            #expect(abs(lifted - past * scale) < 1, "finger \(finger * scale): past the edge by \(lifted), the oracle's \(past * scale)")
            r.touch(.ended, id: 1, at: CGPoint(x: 150, y: 100 + finger * scale), time: t + 0.05)
        }
    }

    /// The oracle's scroll view follows a finger from its first 5 points, the whole translation (motu's
    /// ScrollMotionProbe, captures 50755749498 and 50921653622: a finger 5 points down, the content 2.67
    /// past the top edge, as the band has it for 5 points).
    @Test
    func aFiveFingerMoveScrollsAsTheOraclesDoes() throws {
        let r = renderer()
        let first = try #require(top(of: 0, in: r))
        r.touch(.began, id: 1, at: CGPoint(x: 150, y: 100), time: r.currentTime)
        _ = r.renderFrame(after: 0.05)
        r.touch(.moved, id: 1, at: CGPoint(x: 150, y: 105), time: r.currentTime)
        _ = r.renderFrame(after: 0.05)
        let moved = try #require(top(of: 0, in: r)) - first
        // The band for 5 points in this 500-point viewport: (1 − 1/(5·0.55/500 + 1))·500.
        let banded = (1 - 1 / (5 * 0.55 / 500 + 1)) * 500
        // Within a point, as the band's table: this renderer's scale is 1, its positions whole points
        // (the fork's former 10-point start left the content where it was, 2.7 points off).
        #expect(abs(moved - banded) < 1, "a 5-point move: past the edge by \(moved), the band's \(banded)")
        r.touch(.ended, id: 1, at: CGPoint(x: 150, y: 105), time: r.currentTime + 0.05)
    }

    /// A fling's content slows as the oracle's does: its travel shrinks by e^(−k·0.1) each 0.1 s, k the
    /// oracle's 2.008 per second (an exponential fitted to capture 50755749498's drag 4 after the finger
    /// lifted, within 1.5 points; UIScrollView reports its deceleration rate as 0.998 a millisecond).
    @Test
    func aFlingSlowsAsTheOraclesDoes() throws {
        let r = renderer()
        drag(r, from: 450, by: -100, step: 0.01, hold: false)
        // The fling begins on the frame after the lift's (as an animation does): one frame, then later.
        _ = r.renderFrame(after: 0.016)
        _ = r.renderFrame(after: 0.2)
        var tops: [CGFloat] = []
        for _ in 0 ..< 6 {
            tops.append(try #require(top(of: 0, in: r)))
            _ = r.renderFrame(after: 0.1)
        }
        let expected = exp(-2.008 * 0.1)
        for i in 0 ..< 4 {
            let ratio = (tops[i + 1] - tops[i + 2]) / (tops[i] - tops[i + 1])
            #expect(abs(ratio - expected) < 0.01, "slowed by \(ratio) in 0.1 s, the oracle's \(expected); tops \(tops)")
        }
    }

    @Test
    func aFlingIntoAnEdgeBouncesBackAndTheRowsAreTappedAgain() throws {
        Pressed.rows = []
        let r = renderer()
        let first = try #require(top(of: 0, in: r))
        // Hard flings toward the end, each caught by the next finger where it shows the content: the
        // content goes past its bottom edge and comes back to it.
        var furthest = CGFloat.infinity
        for _ in 0 ..< 3 {
            drag(r, from: 450, by: -300, step: 0.005, hold: false)
            for _ in 0 ..< 30 {
                _ = r.renderFrame(after: 0.016)
                furthest = min(furthest, top(of: 29, in: r) ?? .infinity)
            }
        }
        for _ in 0 ..< 400 { _ = r.renderFrame(after: 0.016) }
        // 30 rows of 50 in 500: at its end the last row's top is 1000 above where it started.
        let end = first + 29 * 50 - 1000
        #expect(furthest < end - 20, "past the edge by \(end - furthest) at most")
        let last = try #require(top(of: 29, in: r))
        #expect(abs(last - end) < 1, "the last row at \(last)")
        _ = r.renderFrame(after: 1)
        #expect(top(of: 29, in: r) == last)
        r.touch(.began, id: 3, at: CGPoint(x: 150, y: 475))
        _ = r.renderFrame(after: 0.05)
        r.touch(.ended, id: 3, at: CGPoint(x: 150, y: 475))
        _ = r.renderFrame(after: 0.05)
        #expect(Pressed.rows == [29])
    }

    @Test
    func aRowIsStillTapped() throws {
        Pressed.rows = []
        let r = renderer()
        r.touch(.began, id: 2, at: CGPoint(x: 150, y: 125))
        _ = r.renderFrame(after: 0.05)
        r.touch(.ended, id: 2, at: CGPoint(x: 150, y: 125))
        _ = r.renderFrame(after: 0.05)
        #expect(Pressed.rows == [2])
    }

    @Test
    func afterADragTheNextFingersStillScrollAndTap() throws {
        Pressed.rows = []
        let r = renderer()
        let before = try #require(top(of: 5, in: r))
        drag(r, from: 400, by: -200)
        let dragged = try #require(top(of: 5, in: r))
        #expect(abs(dragged - (before - 200)) < 1)
        drag(r, from: 200, by: 100)
        let back = try #require(top(of: 5, in: r))
        #expect(abs(back - (dragged + 100)) < 1)
        // A tap on the row under (150, 125): row (125 - back's offset) / 50.
        let offset = before - back
        let row = Int((125 + offset) / 50)
        r.touch(.began, id: 3, at: CGPoint(x: 150, y: 125), time: r.currentTime)
        _ = r.renderFrame(after: 0.05)
        r.touch(.ended, id: 3, at: CGPoint(x: 150, y: 125), time: r.currentTime)
        _ = r.renderFrame(after: 0.05)
        #expect(Pressed.rows == [row])
    }

    @Test
    func aRowIsReadByItsOwnFrameNotTheScrollViews() throws {
        let r = _HeadlessRenderer(rootView: AnyView(
            ScrollView { Text("Lab").frame(height: 30) }.frame(width: 240, height: 100)
        ), width: 300, height: 300, scale: 1, touches: true)
        r.enableAccessibility()
        _ = r.render()
        let lab = try #require(r.accessibilityNodes().first { $0.label == "Lab" })
        let frame = try #require(lab.frame)
        #expect(frame[3] < 40, "\(frame)")
        #expect(frame[2] < 100, "\(frame)")
    }

    private struct Shelf: View {
        var name: String
        var body: some View {
            ScrollView(.horizontal) { HStack { ForEach(0 ..< 9) { Text("\(name)\($0)").frame(width: 90, height: 60) } } }.frame(height: 60)
        }
    }

    /// Snappable (motu's ios-apps run 52749864338): a carousel in a page or a list is moved by a finger that goes
    /// sideways, the page by one that goes up.
    @Test(arguments: [false, true])
    func aCarouselInAPageIsMovedSideways(inList: Bool) throws {
        let rows = ForEach(0 ..< 30) { Text("Row \($0)").frame(height: 40) }
        let page = inList ? AnyView(List { Shelf(name: "a"); rows }.listStyle(.plain)) : AnyView(ScrollView { Shelf(name: "a"); rows })
        let r = _HeadlessRenderer(rootView: page, width: 300, height: 500, scale: 1, touches: true)
        _ = r.render()
        func place(_ text: String) -> [CGFloat]? { r.render().items.first { $0.text == text }?.frame }
        func drag(by dx: CGFloat, _ dy: CGFloat) {
            for i in 0 ... 10 {
                _ = r.renderFrame(after: 0.05)
                let k = CGFloat(i) / 10
                r.touch(i == 0 ? .began : .moved, id: 1, at: CGPoint(x: 200 + dx * k, y: 40 + dy * k), time: r.currentTime)
            }
            _ = r.renderFrame(after: 0.3)
            r.touch(.ended, id: 1, at: CGPoint(x: 200 + dx, y: 40 + dy), time: r.currentTime)
            for _ in 0 ..< 60 { _ = r.renderFrame(after: 0.05) }
        }
        let card = try #require(place("a2")), row = try #require(place("Row 3"))
        drag(by: -100, 0)
        let moved = try #require(place("a2"))
        #expect(moved[0] < card[0] - 80 && moved[1] == card[1], "\(card) \(moved)")
        #expect(place("Row 3") == row)
        drag(by: 0, -30)
        #expect(try #require(place("Row 3"))[1] < row[1] - 15)
        #expect(place("a2")?[0] == moved[0])
    }
}
#endif
