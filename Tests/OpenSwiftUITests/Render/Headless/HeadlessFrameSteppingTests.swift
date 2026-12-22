//
//  HeadlessFrameSteppingTests.swift
//  OpenSwiftUITests

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) import OpenSwiftUI
import Testing

private struct SpringSlide: View {
    var moved: Bool
    var animation: Animation = .interpolatingSpring(duration: 0.5, bounce: 0.3)
    var body: some View {
        Color.red
            .frame(width: 10, height: 10)
            .offset(x: moved ? 100 : 0)
            .animation(animation, value: moved)
            .frame(width: 200, alignment: .leading)
    }
}

// The headless host runs a whole view graph: OpenAttributeGraph cannot yet.
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag))
struct HeadlessFrameSteppingTests {
    private func x(_ snapshot: _HeadlessSnapshot) throws -> Double {
        try Double(#require(snapshot.items.first { $0.kind == .fill }).frame[0])
    }

    /// What a snapshot draws: its items' identities come from a counter the whole process shares,
    /// so two renderers give the same view different ones.
    private func drawn(_ snapshot: _HeadlessSnapshot) -> _HeadlessSnapshot {
        var snapshot = snapshot
        for index in snapshot.items.indices { snapshot.items[index].identity = 0 }
        return snapshot
    }

    /// A renderer drawn at rest at `start`, then told to move with `animation`.
    private func springing(at start: Double, _ animation: Animation = .interpolatingSpring(duration: 0.5, bounce: 0.3)) -> _HeadlessRenderer {
        let renderer = _HeadlessRenderer(rootView: AnyView(SpringSlide(moved: false, animation: animation)), width: 200, scale: 2)
        _ = renderer.renderFrame(at: start)
        renderer.update(rootView: AnyView(SpringSlide(moved: true, animation: animation)))
        return renderer
    }

    /// The frame times of a 30 FPS host from `start`.
    private func frames(from start: Double, count: Int) -> [Double] {
        (0..<count).map { start + Double($0) / 30 }
    }

    @Test
    func aSpringSteppedAtFixedTimestampsFollowsItsCurve() throws {
        let start = 2.0
        let renderer = springing(at: start)
        var places: [(time: Double, x: Double)] = []
        for time in frames(from: start, count: 45) {
            places.append((time, try x(renderer.renderFrame(at: time))))
            // Not settled: every frame is one step, and the spring wants the next.
            if places.count < 20 { #expect(renderer.nextFrameIn != nil) }
        }
        // The animator starts its clock over its first frames (`AnimatorState.update`): the spring's
        // time starts 1/60 s before the first frame it moves in. From there each frame is the
        // spring's closed form at the frame's time.
        let moving = try #require(places.firstIndex { $0.x != 0 })
        #expect(moving > 0 && moving < 5)
        let begin = places[moving].time - 1.0 / 60
        let spring = Spring(duration: 0.5, bounce: 0.3)
        for place in places[moving...] {
            let expected = spring.value(target: 100.0, time: place.time - begin)
            #expect(abs(place.x - expected) < 1e-6, "at \(place.time - begin) s: \(place.x), not \(expected)")
        }
        // It overshoots (bounce 0.3), then comes to rest at its end.
        #expect(places.map(\.x).max()! > 104)
        #expect(abs(try x(renderer.renderFrame(at: start + 3)) - 100) < 1e-6)
        #expect(try x(renderer.renderFrame(at: start + 5)) == 100)
    }

    @Test
    func framesAtTheSameTimestampsDrawTheSame() throws {
        let start = 1.0
        let times = frames(from: start, count: 24)
        // A fluid spring integrates its own steps: still the same at the same times.
        let fluid = Animation.spring(duration: 0.5, bounce: 0.3)
        let a = springing(at: start, fluid)
        let b = springing(at: start, fluid)
        var first: [Double] = []
        for time in times {
            let snapshot = a.renderFrame(at: time)
            #expect(drawn(snapshot) == drawn(b.renderFrame(at: time)))
            first.append(try x(snapshot))
        }
        #expect(Set(first).count > 10)
        // Once it runs, frames between the same ones do not change where it is at those. (Over its
        // first frames the animator sets its clock from the frames it gets: `AnimatorState.update`.)
        let finer = springing(at: start, fluid)
        var second: [Double] = []
        for (index, time) in times.enumerated() {
            if index > 6 { _ = finer.renderFrame(at: time - 1.0 / 60) }
            second.append(try x(finer.renderFrame(at: time)))
        }
        #expect(zip(first, second).allSatisfy { abs($0 - $1) < 1e-9 })
    }

    @Test
    func theClockNeverGoesBack() throws {
        let renderer = springing(at: 1)
        for time in frames(from: 1, count: 7) { _ = renderer.renderFrame(at: time) }
        let at = try x(renderer.renderFrame(at: 1.25))
        #expect(renderer.currentTime == 1.25)
        #expect(try x(renderer.renderFrame(at: 0.5)) == at)
        #expect(renderer.currentTime == 1.25)
    }

    @Test
    func aFirstFrameIsSizedToFitAsASettledRenderIs() throws {
        let renderer = _HeadlessRenderer(rootView: AnyView(SpringSlide(moved: false)), width: 200, scale: 2)
        let first = renderer.renderFrame(at: 0)
        #expect(first.width == 200 && first.height == 10)
        let settled = _HeadlessRenderer(rootView: AnyView(SpringSlide(moved: false)), width: 200, scale: 2).render()
        #expect(drawn(first) == drawn(settled))
    }

    @Test
    func aSettledRenderStillRunsTheSpringToItsEnd() throws {
        let renderer = _HeadlessRenderer(rootView: AnyView(SpringSlide(moved: false)), width: 200, scale: 2)
        _ = renderer.render()
        renderer.update(rootView: AnyView(SpringSlide(moved: true)))
        #expect(try x(renderer.render()) == 100)
    }

    @Test
    func noFrameIsWantedOnceTheSpringHasComeToRest() throws {
        let start = 1.0
        let renderer = springing(at: start)
        // At rest before the change: nothing wanted. The change wants a frame at once.
        let rest = _HeadlessRenderer(rootView: AnyView(SpringSlide(moved: false)), width: 200, scale: 2)
        _ = rest.renderFrame(at: 0)
        #expect(rest.nextFrameIn == nil)
        #expect(renderer.nextFrameIn == 0)
        // Stepped at 30 FPS: frames are wanted while it moves, then none once it is at its target.
        var stoppedAt: Double?
        var lastX = 0.0
        for time in frames(from: start, count: 90) {
            lastX = try x(renderer.renderFrame(at: time))
            if renderer.nextFrameIn == nil {
                stoppedAt = time
                break
            }
        }
        let stop = try #require(stoppedAt, "frames still wanted 3 s after a 0.5 s spring")
        #expect(stop - start > 0.5 && stop - start < 2)
        // Within 1e-4 of the 100 pt it moved: below a hundredth of a point.
        #expect(abs(lastX - 100) < 0.01)
        // Nothing moves: a later frame draws the same and still wants none.
        #expect(abs(try x(renderer.renderFrame(at: stop + 1)) - lastX) < 0.01)
        #expect(renderer.nextFrameIn == nil)
        // A new change wants frames again.
        renderer.update(rootView: AnyView(SpringSlide(moved: false)))
        #expect(renderer.nextFrameIn == 0)
        _ = renderer.renderFrame(at: stop + 2)
        _ = renderer.renderFrame(at: stop + 2 + 1.0 / 30)
        #expect(renderer.nextFrameIn != nil)
    }

    @Test
    func aDelayedAnimationStillWantsFramesWhileItWaits() throws {
        let start = 1.0
        let renderer = springing(at: start, .interpolatingSpring(duration: 0.5, bounce: 0.3).delay(0.5))
        for time in frames(from: start, count: 12) {
            #expect(try x(renderer.renderFrame(at: time)) == 0)
            #expect(renderer.nextFrameIn != nil, "at \(time - start) s")
        }
    }
}
#endif
