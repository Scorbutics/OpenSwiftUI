//
//  HeadlessFrameTracerTests.swift
//  OpenSwiftUITests

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) import OpenSwiftUI
import Testing

private struct TracedSlide: View {
    var moved: Bool
    var body: some View {
        Color.red
            .frame(width: 10, height: 10)
            .offset(x: moved ? 50 : 0)
            .animation(.linear(duration: 1), value: moved)
            .frame(width: 100, alignment: .leading)
    }
}

// The headless host runs a whole view graph: OpenAttributeGraph cannot yet.
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag))
struct HeadlessFrameTracerTests {
    private func renderer(moved: Bool = false) -> _HeadlessRenderer {
        _HeadlessRenderer(rootView: AnyView(TracedSlide(moved: moved)), width: 100, scale: 2)
    }

    @Test(.enabled(if: !HeadlessFrameTracer.isEnabledByEnvironment))
    func offByDefault() {
        let renderer = renderer()
        #expect(!renderer.tracesFrames)
        _ = renderer.render()
        _ = renderer.renderFrame(after: 1.0 / 30)
        #expect(renderer.takeFrameTimings().isEmpty)
        #expect(HeadlessFrameTracer.active == nil)
    }

    @Test
    func aLiveFrameIsOneTimedFrameAtTheClock() throws {
        let renderer = renderer()
        renderer.tracesFrames = true
        _ = renderer.render()
        _ = renderer.takeFrameTimings()
        renderer.update(rootView: AnyView(TracedSlide(moved: true)))
        let before = renderer.currentTime
        _ = renderer.renderFrame(after: 0.25)
        let frames = renderer.takeFrameTimings()
        try #require(frames.count == 1)
        let frame = frames[0]
        #expect(frame.timestamp == before + 0.25)
        #expect(frame.input >= 0 && frame.update > 0 && frame.displayList > 0)
        #expect(frame.total == frame.input + frame.update + frame.displayList)
        // Taken: the record starts afresh.
        #expect(renderer.takeFrameTimings().isEmpty)
        #expect(HeadlessFrameTracer.active == nil)
    }

    @Test
    func aSettledRenderIsTimedFrameByFrame() {
        let renderer = renderer()
        renderer.tracesFrames = true
        _ = renderer.render()
        _ = renderer.takeFrameTimings()
        renderer.update(rootView: AnyView(TracedSlide(moved: true)))
        _ = renderer.render()
        let frames = renderer.takeFrameTimings()
        // The first frame, then the steps that run the one-second animation to its end.
        #expect(frames.count >= 3)
        #expect(zip(frames, frames.dropFirst()).allSatisfy { $0.timestamp <= $1.timestamp })
        #expect(frames.allSatisfy { $0.input >= 0 && $0.update >= 0 && $0.displayList >= 0 })
    }

    /// What a snapshot draws: its items' identities come from a counter the whole process shares,
    /// so two renderers give the same view different ones.
    private func drawn(_ snapshot: _HeadlessSnapshot) -> _HeadlessSnapshot {
        var snapshot = snapshot
        for index in snapshot.items.indices { snapshot.items[index].identity = 0 }
        return snapshot
    }

    @Test
    func tracingDoesNotChangeWhatIsDrawn() {
        let plain = renderer()
        let traced = renderer()
        traced.tracesFrames = true
        #expect(drawn(plain.render()) == drawn(traced.render()))
        plain.update(rootView: AnyView(TracedSlide(moved: true)))
        traced.update(rootView: AnyView(TracedSlide(moved: true)))
        for _ in 0..<4 {
            #expect(drawn(plain.renderFrame(after: 0.2)) == drawn(traced.renderFrame(after: 0.2)))
        }
        #expect(drawn(plain.render()) == drawn(traced.render()))
    }

    @Test
    func timingsAreData() throws {
        let timing = _HeadlessFrameTiming(timestamp: 1, input: 0.001, update: 0.002, displayList: 0.003)
        let data = try JSONEncoder().encode(timing)
        #expect(try JSONDecoder().decode(_HeadlessFrameTiming.self, from: data) == timing)
    }
}
#endif
