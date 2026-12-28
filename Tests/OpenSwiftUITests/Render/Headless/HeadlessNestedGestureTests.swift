//
//  HeadlessNestedGestureTests.swift
//  OpenSwiftUITests
//
//  Which of two gestures on one view a finger's tap goes to, and whether a pushed page follows what its link is made of:
//  the oracle's answers (motu's Smalls, run 52091484155).

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) import OpenSwiftUI
import Testing

// The headless host runs a whole view graph: OpenAttributeGraph cannot yet.
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessNestedGestureTests {
    private final class Log { var said: [String] = [] }

    private func tap(_ r: _HeadlessRenderer, _ p: CGPoint) {
        r.touch(.began, id: 1, at: p, time: r.currentTime)
        _ = r.renderFrame(after: 0.05)
        r.touch(.ended, id: 1, at: p, time: r.currentTime)
        for _ in 0 ..< 30 { _ = r.renderFrame(after: 0.05) }
    }

    /// A gesture's own waits (a long press's half second, a second tap's) are on the system's clock.
    private func wait(_ seconds: Double) {
        let end = Date(timeIntervalSinceNow: seconds)
        while Date() < end { if !RunLoop.main.run(mode: .default, before: end) { Thread.sleep(forTimeInterval: 0.01) } }
    }

    private func rendered(_ view: some View) -> _HeadlessRenderer {
        let r = _HeadlessRenderer(rootView: AnyView(view), width: 402, height: 874, scale: 1, touches: true)
        for _ in 0 ..< 20 { _ = r.renderFrame(after: 0.05) }
        return r
    }

    @Test
    func aTapGoesToTheTapGestureHoweverItIsNested() {
        let log = Log()
        let row = Color.red.frame(width: 300, height: 50)
        let r = rendered(VStack(spacing: 0) {
            row.onTapGesture { log.said.append("one tap") }.onLongPressGesture { log.said.append("one long") }
            row.onLongPressGesture { log.said.append("two long") }.onTapGesture { log.said.append("two tap") }
            Button { log.said.append("three button") } label: {
                row.onTapGesture { log.said.append("three tap") }.onLongPressGesture { log.said.append("three long") }
            }
            .buttonStyle(PlainButtonStyle())
            Button { log.said.append("four button") } label: { row.onTapGesture { log.said.append("four tap") } }
            row.onTapGesture { log.said.append("five inner") }.onTapGesture { log.said.append("five outer") }
            row.onTapGesture(count: 2) { log.said.append("six double") }.onTapGesture { log.said.append("six tap") }
            row.gesture(LongPressGesture().onEnded { _ in log.said.append("seven long") }).onTapGesture { log.said.append("seven tap") }
            Spacer()
        }
        .frame(width: 402, height: 874))
        for index in 0 ..< 7 {
            tap(r, CGPoint(x: 201, y: 25 + 50 * CGFloat(index)))
            // Six waits for a second tap.
            wait(0.4)
        }
        #expect(log.said == ["one tap", "two tap", "three tap", "four tap", "five inner", "six tap", "seven tap"])
    }

    @Test
    func aLongPressInsideATapIsStillALongPress() {
        let log = Log()
        let r = rendered(Color.red.onLongPressGesture { log.said.append("long") }.onTapGesture { log.said.append("tap") }.frame(width: 402, height: 874))
        let p = CGPoint(x: 201, y: 437)
        r.touch(.began, id: 1, at: p)
        wait(0.6)
        r.touch(.ended, id: 1, at: p)
        #expect(log.said == ["long"])
    }

    /// A finger held is the content's though the scroll view might have moved, and scrolls after that; one that moves at
    /// once only scrolls (motu's Holds, run 52205564267).
    @Test
    func aLongPressInAScrollView() {
        let log = Log()
        let r = rendered(ScrollView {
            Color.red.frame(width: 402, height: 300).onLongPressGesture(minimumDuration: 0.3) { log.said.append("long") }
            Color.blue.frame(width: 402, height: 900)
        })
        func top() -> Double { r.render().items.map { $0.frame[1] }.min() ?? 0 }
        let p = CGPoint(x: 201, y: 250), start = top()
        r.touch(.began, id: 1, at: p)
        wait(0.4)
        r.touch(.moved, id: 1, at: p)
        _ = r.renderFrame(after: 0.05)
        #expect(log.said == ["long"])
        r.touch(.moved, id: 1, at: CGPoint(x: p.x, y: p.y - 60))
        _ = r.renderFrame(after: 0.05)
        r.touch(.moved, id: 1, at: CGPoint(x: p.x, y: p.y - 60))
        _ = r.renderFrame(after: 0.05)
        #expect(top() < start - 40, "\(start) \(top())")
        r.touch(.moved, id: 1, at: p)
        _ = r.renderFrame(after: 0.05)
        r.touch(.ended, id: 1, at: p)
        for _ in 0 ..< 20 { _ = r.renderFrame(after: 0.05) }
        #expect(abs(top() - start) < 1, "\(start) \(top())")
        r.touch(.began, id: 2, at: p)
        for step in 1 ... 6 {
            r.touch(.moved, id: 2, at: CGPoint(x: p.x, y: p.y - 10 * CGFloat(step)))
            _ = r.renderFrame(after: 0.05)
        }
        #expect(top() < start - 40, "\(start) \(top())")
        wait(0.4)
        r.touch(.ended, id: 2, at: CGPoint(x: p.x, y: p.y - 60))
        for _ in 0 ..< 10 { _ = r.renderFrame(after: 0.05) }
        #expect(log.said == ["long"])
    }

    /// A long press, then a drag of the same finger: each is said as it goes.
    @Test(arguments: [false, true])
    func aDragAfterALongPressIsFollowed(inScrollView: Bool) {
        let log = Log()
        let view = Color.red.frame(width: 402, height: 300).gesture(
            LongPressGesture(minimumDuration: 0.3).sequenced(before: DragGesture(minimumDistance: 0))
                .onChanged {
                    switch $0 {
                    case let .first(pressed): log.said.append("first \(pressed)")
                    case let .second(pressed, drag): log.said.append("second \(pressed) \(drag.map { "\(Int($0.translation.height))" } ?? "-")")
                    }
                }
                .onEnded { _ in log.said.append("ended") }
        )
        let r = rendered(inScrollView ? AnyView(ScrollView { view }) : AnyView(view.frame(width: 402, height: 874, alignment: .top)))
        let p = CGPoint(x: 201, y: 150)
        r.touch(.began, id: 1, at: p)
        _ = r.renderFrame(after: 0.05)
        wait(0.4)
        // A finger is never quite still (and the timer that ends the wait is on the main run loop, which no test runs).
        r.touch(.moved, id: 1, at: p)
        _ = r.renderFrame(after: 0.05)
        for y in [20.0, 40] {
            r.touch(.moved, id: 1, at: CGPoint(x: p.x, y: p.y + y))
            _ = r.renderFrame(after: 0.05)
        }
        r.touch(.ended, id: 1, at: CGPoint(x: p.x, y: p.y + 40))
        for _ in 0 ..< 10 { _ = r.renderFrame(after: 0.05) }
        #expect(log.said.contains("second true 20") && log.said.last == "ended", "\(log.said)")
    }

    private struct Follow: View {
        @State private var isOn = false

        var body: some View {
            NavigationView {
                List {
                    NavigationLink("link") {
                        if isOn { Text("page on") } else { Text("page off").toolbar { Button("flip") { isOn = true } } }
                    }
                }
            }
        }
    }

    @Test
    func aPushedPageFollowsWhatItsLinkIsMadeOf() throws {
        let r = rendered(Follow())
        func texts() -> [(String, [CGFloat])] {
            r.renderFrame(after: 0.05).items.compactMap { item in item.kind == .text ? item.text.map { ($0, item.frame) } : nil }
        }
        func press(_ text: String) throws {
            let frame = try #require(texts().first { $0.0 == text }?.1, "no \(text) in \(texts().map(\.0))")
            tap(r, CGPoint(x: frame[0] + 3, y: frame[1] + 3))
        }
        try press("link")
        #expect(texts().contains { $0.0 == "page off" })
        try press("flip")
        #expect(texts().contains { $0.0 == "page on" })
        #expect(!texts().contains { $0.0 == "page off" })
    }
}
#endif
