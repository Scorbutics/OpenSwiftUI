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

    @Test
    func aDragMovesTheContentWithTheFinger() throws {
        let r = renderer()
        let before = try #require(top(of: 5, in: r))
        drag(r, from: 400, by: -200)
        let after = try #require(top(of: 5, in: r))
        #expect(abs(after - (before - 200)) < 1)
    }

    @Test
    func aFlingCarriesTheContentOnAndItComesToRest() throws {
        let r = renderer()
        let before = try #require(top(of: 5, in: r))
        drag(r, from: 400, by: -150, step: 0.01, hold: false)
        let lifted = try #require(top(of: 5, in: r))
        for _ in 0 ..< 200 { _ = r.renderFrame(after: 0.016) }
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
        drag(r, from: 100, by: 300)
        #expect(top(of: 0, in: r) == first)
        for _ in 0 ..< 4 { drag(r, from: 450, by: -400) }
        // 30 rows of 50 in 500: scrolled at most 1000, the last row's bottom at the bottom.
        let last = try #require(top(of: 29, in: r))
        #expect(abs(last - (first + 29 * 50 - 1000)) < 1)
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
}
#endif
