//
//  PhaseAnimatorTests.swift
//  OpenSwiftUITests

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
import OpenSwiftUI
import Testing

/// A square 10 wide, as far right as its phase says.
private struct Slide: View {
    var trigger: Int
    var body: some View {
        Color.red
            .frame(width: 10, height: 10)
            .phaseAnimator([0.0, 40.0, 20.0], trigger: trigger) { content, x in
                content.offset(x: x)
            } animation: { _ in .linear(duration: 1) }
            .frame(width: 100, alignment: .leading)
    }
}

private struct Loop: View {
    var animation: Animation?
    var body: some View {
        PhaseAnimator([0.0, 40.0]) { x in
            Color.red.frame(width: 10, height: 10).offset(x: x)
        } animation: { _ in animation }
        .frame(width: 100, alignment: .leading)
    }
}

/// LabProbes.PhaseAnimatorProbe's "midway linear": phases of 0.3 s, saying which it was asked for.
private struct Midway: View {
    final class Log { var asked: [Int] = [] }
    var trigger: Int
    var log: Log
    var body: some View {
        PhaseAnimator([1, 2, 3], trigger: trigger) { phase in
            Text("phase \(phase)")
        } animation: { phase in
            log.asked.append(phase)
            return .linear(duration: 0.3)
        }
    }
}

// The headless host runs a whole view graph: OpenAttributeGraph cannot yet.
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag))
struct PhaseAnimatorTests {
    private func x(_ snapshot: _HeadlessSnapshot) throws -> CGFloat {
        try #require(snapshot.items.first { $0.kind == .fill }).frame[0]
    }

    private func renderer<V: View>(_ view: V) -> _HeadlessRenderer {
        _HeadlessRenderer(rootView: AnyView(view), width: 100, scale: 2)
    }

    @Test
    func aTriggerGoesThroughThePhasesAndBackToTheFirst() throws {
        let renderer = renderer(Slide(trigger: 0))
        #expect(try x(renderer.render()) == 0)
        #expect(renderer.nextFrameIn == nil)
        renderer.update(rootView: AnyView(Slide(trigger: 1)))
        var places: [CGFloat] = []
        for _ in 0..<80 { places.append(try x(renderer.renderFrame(after: 0.05))) }
        // Out to the second phase, back to the third, and home.
        let furthest = try #require(places.max())
        #expect(furthest > 36)
        #expect(places.contains { $0 > 18 && $0 < 22 })
        #expect(places.last == 0)
        #expect(renderer.nextFrameIn == nil)
        // The same trigger again goes nowhere.
        renderer.update(rootView: AnyView(Slide(trigger: 1)))
        #expect(try x(renderer.renderFrame(after: 0.5)) == 0)
        #expect(renderer.nextFrameIn == nil)
    }

    @Test
    func aTriggerOnTheWayStartsOver() throws {
        let renderer = renderer(Slide(trigger: 0))
        _ = renderer.render()
        renderer.update(rootView: AnyView(Slide(trigger: 1)))
        // On its way from the second phase to the third.
        for _ in 0..<35 { _ = renderer.renderFrame(after: 0.05) }
        #expect(try x(renderer.renderFrame(after: 0)) < 36)
        renderer.update(rootView: AnyView(Slide(trigger: 2)))
        var places: [CGFloat] = []
        for _ in 0..<100 { places.append(try x(renderer.renderFrame(after: 0.05))) }
        #expect(try #require(places.max()) > 36)
        #expect(places.last == 0)
        #expect(renderer.nextFrameIn == nil)
    }

    /// Triggered again half a second in, at a display's pace (iOS: "asked 2-3-2-3-1").
    @Test
    func atADisplaysPaceItKeepsTheOraclesTime() {
        let log = Midway.Log()
        let renderer = renderer(Midway(trigger: 0, log: log))
        _ = renderer.render()
        renderer.update(rootView: AnyView(Midway(trigger: 1, log: log)))
        for _ in 0..<30 { _ = renderer.renderFrame(after: 1.0 / 60) }
        renderer.update(rootView: AnyView(Midway(trigger: 2, log: log)))
        for _ in 0..<90 { _ = renderer.renderFrame(after: 1.0 / 60) }
        #expect(log.asked == [2, 3, 2, 3, 1])
        #expect(renderer.nextFrameIn == nil)
    }

    @Test
    func withoutATriggerItGoesRound() throws {
        let renderer = renderer(Loop(animation: .linear(duration: 1)))
        _ = renderer.render()
        var places: [CGFloat] = []
        for _ in 0..<100 { places.append(try x(renderer.renderFrame(after: 0.05))) }
        let steps: [CGFloat] = zip(places, places.dropFirst()).map { $1 - $0 }.filter { $0 != 0 }
        let turns = zip(steps, steps.dropFirst()).filter { ($0 < 0) != ($1 < 0) }.count
        #expect(turns >= 3)
        #expect(renderer.nextFrameIn != nil)
    }

    @Test(.timeLimit(.minutes(1)))
    func phasesThatTakeNoTimeStillEndAFrame() throws {
        let renderer = renderer(Loop(animation: nil))
        _ = renderer.render()
        for _ in 0..<5 {
            let place = try x(renderer.renderFrame(after: 0.05))
            #expect(place == 0 || place == 40)
        }
    }
}
#endif
