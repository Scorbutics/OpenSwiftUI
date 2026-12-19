//
//  KeyframeAnimatorTests.swift
//  OpenSwiftUITests

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
import OpenSwiftUI
import Testing

/// A square 10 wide, as far right as its animator says.
private struct Slide: View {
    var trigger: Int
    var body: some View {
        Color.red
            .frame(width: 10, height: 10)
            .keyframeAnimator(initialValue: 0.0, trigger: trigger) { content, x in
                content.offset(x: x)
            } keyframes: { x in
                LinearKeyframe(x + 40, duration: 1)
            }
            .frame(width: 100, alignment: .leading)
    }
}

private struct Loop: View {
    var repeating: Bool
    var body: some View {
        KeyframeAnimator(initialValue: 0.0, repeating: repeating) { x in
            Color.red.frame(width: 10, height: 10).offset(x: x)
        } keyframes: { _ in
            MoveKeyframe(0.0)
            LinearKeyframe(40, duration: 1)
        }
        .frame(width: 100, alignment: .leading)
    }
}

// The headless host runs a whole view graph: OpenAttributeGraph cannot yet.
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag))
struct KeyframeAnimatorTests {
    private func x(_ snapshot: _HeadlessSnapshot) throws -> CGFloat {
        try #require(snapshot.items.first { $0.kind == .fill }).frame[0]
    }

    private func renderer<V: View>(_ view: V) -> _HeadlessRenderer {
        _HeadlessRenderer(rootView: AnyView(view), width: 100, scale: 2)
    }

    @Test
    func aTriggerPlaysTheKeyframesOnceFromWhereTheValueIs() throws {
        let renderer = renderer(Slide(trigger: 0))
        #expect(try x(renderer.render()) == 0)
        #expect(renderer.nextFrameIn == nil)
        renderer.update(rootView: AnyView(Slide(trigger: 1)))
        #expect(try x(renderer.renderFrame(after: 0)) == 0)
        #expect(try x(renderer.renderFrame(after: 0.25)) == 10)
        #expect(try x(renderer.renderFrame(after: 0.25)) == 20)
        #expect(renderer.nextFrameIn != nil)
        #expect(try x(renderer.renderFrame(after: 0.75)) == 40)
        #expect(renderer.nextFrameIn == nil)
        // The same trigger again plays nothing; another goes on from the end.
        renderer.update(rootView: AnyView(Slide(trigger: 1)))
        #expect(try x(renderer.render()) == 40)
        renderer.update(rootView: AnyView(Slide(trigger: 2)))
        #expect(try x(renderer.render()) == 80)
    }

    @Test
    func aTriggerOnTheWayStartsFromThere() throws {
        let renderer = renderer(Slide(trigger: 0))
        _ = renderer.render()
        renderer.update(rootView: AnyView(Slide(trigger: 1)))
        _ = renderer.renderFrame(after: 0)
        #expect(try x(renderer.renderFrame(after: 0.5)) == 20)
        renderer.update(rootView: AnyView(Slide(trigger: 2)))
        #expect(try x(renderer.renderFrame(after: 0)) == 20)
        #expect(try x(renderer.renderFrame(after: 0.5)) == 40)
        #expect(try x(renderer.render()) == 60)
    }

    @Test
    func aRepeatingAnimatorGoesRound() throws {
        let renderer = renderer(Loop(repeating: true))
        // A settled render ends all the same, wherever the animator is then.
        let start = try x(renderer.render())
        /// How far right of there, going round.
        func gone(after interval: Double) throws -> CGFloat {
            (try x(renderer.renderFrame(after: interval)) - start + 80).truncatingRemainder(dividingBy: 40)
        }
        #expect(try gone(after: 0.25) == 10)
        #expect(try gone(after: 0.5) == 30)
        // Half a second more is past the end: the next round starts when this one ended.
        #expect(try gone(after: 0.5) == 10)
        #expect(renderer.nextFrameIn != nil)
    }

    @Test
    func anAnimatorThatDoesNotRepeatStaysAtTheBeginning() throws {
        let renderer = renderer(Loop(repeating: false))
        #expect(try x(renderer.render()) == 0)
        #expect(renderer.nextFrameIn == nil)
        // Told to repeat, it starts; told not to, it goes back.
        renderer.update(rootView: AnyView(Loop(repeating: true)))
        _ = renderer.renderFrame(after: 0)
        #expect(try x(renderer.renderFrame(after: 0.25)) == 10)
        renderer.update(rootView: AnyView(Loop(repeating: false)))
        #expect(try x(renderer.renderFrame(after: 0.25)) == 0)
        #expect(renderer.nextFrameIn == nil)
    }
}
#endif
