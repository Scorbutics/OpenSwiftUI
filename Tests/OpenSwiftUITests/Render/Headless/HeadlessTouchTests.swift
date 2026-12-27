//
//  HeadlessTouchTests.swift
//  OpenSwiftUITests

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) import OpenSwiftUI
import Testing

@MainActor
private final class Seen {
    static var swipes: [CGSize] = []
    static var taps = 0
}

private struct Swipeable: View {
    var body: some View {
        Color.gray
            .frame(width: 200, height: 200)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 24).onEnded { value in
                MainActor.assumeIsolated { Seen.swipes.append(value.translation) }
            })
    }
}

private struct Tappable: View {
    var body: some View {
        Color.gray
            .frame(width: 200, height: 200)
            .onTapGesture { MainActor.assumeIsolated { Seen.taps += 1 } }
    }
}

// The headless host runs a whole view graph: OpenAttributeGraph cannot yet.
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessTouchTests {
    private func swipe(_ renderer: _HeadlessRenderer, from: CGPoint, by: CGSize, id: Int) {
        renderer.touch(.began, id: id, at: from)
        for step in 1 ... 10 {
            _ = renderer.renderFrame(after: 0.016)
            let f = CGFloat(step) / 10
            renderer.touch(.moved, id: id, at: CGPoint(x: from.x + by.width * f, y: from.y + by.height * f))
        }
        _ = renderer.renderFrame(after: 0.016)
        renderer.touch(.ended, id: id, at: CGPoint(x: from.x + by.width, y: from.y + by.height))
        _ = renderer.renderFrame(after: 0.016)
    }

    @Test
    func aFingerDraggedAcrossAViewEndsItsDragGestureWithTheTranslation() {
        Seen.swipes = []
        let renderer = _HeadlessRenderer(rootView: AnyView(Swipeable()), width: 200, height: 200, touches: true)
        _ = renderer.render()
        swipe(renderer, from: CGPoint(x: 150, y: 100), by: CGSize(width: -100, height: 0), id: 1)
        swipe(renderer, from: CGPoint(x: 100, y: 150), by: CGSize(width: 0, height: -100), id: 2)
        #expect(Seen.swipes.count == 2)
        #expect(Seen.swipes.first.map { abs($0.width + 100) < 1 && abs($0.height) < 1 } == true)
        #expect(Seen.swipes.last.map { abs($0.width) < 1 && abs($0.height + 100) < 1 } == true)
    }

    @Test
    func aRendererMadeWithoutTouchesTakesNone() {
        Seen.taps = 0
        let renderer = _HeadlessRenderer(rootView: AnyView(Tappable()), width: 200, height: 200)
        _ = renderer.render()
        #expect(!renderer.touch(.began, id: 1, at: CGPoint(x: 100, y: 100)))
        renderer.touch(.ended, id: 1, at: CGPoint(x: 100, y: 100))
        _ = renderer.renderFrame(after: 0.016)
        #expect(Seen.taps == 0)
    }

    @Test
    func aFingerThatMovesLessThanTheMinimumDistanceIsNoDrag() {
        Seen.swipes = []
        let renderer = _HeadlessRenderer(rootView: AnyView(Swipeable()), width: 200, height: 200, touches: true)
        _ = renderer.render()
        swipe(renderer, from: CGPoint(x: 100, y: 100), by: CGSize(width: 10, height: 0), id: 1)
        #expect(Seen.swipes.isEmpty)
    }

    @Test
    func aFingerPutDownAndLiftedInPlaceTapsWhatIsUnderIt() {
        Seen.taps = 0
        let renderer = _HeadlessRenderer(rootView: AnyView(Tappable()), width: 200, height: 200, touches: true)
        _ = renderer.render()
        renderer.touch(.began, id: 1, at: CGPoint(x: 100, y: 100))
        _ = renderer.renderFrame(after: 0.05)
        renderer.touch(.ended, id: 1, at: CGPoint(x: 100, y: 100))
        _ = renderer.renderFrame(after: 0.016)
        #expect(Seen.taps == 1)
        // Outside the view: nothing under the finger to take it.
        renderer.touch(.began, id: 2, at: CGPoint(x: 100, y: 400))
        renderer.touch(.ended, id: 2, at: CGPoint(x: 100, y: 400))
        _ = renderer.renderFrame(after: 0.016)
        #expect(Seen.taps == 1)
    }

    /// The touch after one whose gesture replaced what it touched: the new view takes it.
    @Test
    func aViewThatReplacesTheOneTappedTakesTheNextTap() {
        struct Replaced: View {
            @State private var step = 0
            var body: some View {
                if step == 0 {
                    Button("First") { step = 1 }.frame(width: 200, height: 200)
                } else {
                    Color.red.overlay { Text("Step \(step)") }.onTapGesture { step += 1 }
                }
            }
        }
        let renderer = _HeadlessRenderer(rootView: AnyView(Replaced()), width: 200, height: 200, touches: true)
        _ = renderer.render()
        for step in 1 ... 3 {
            renderer.touch(.began, id: 1, at: CGPoint(x: 100, y: 100))
            _ = renderer.renderFrame(after: 0.05)
            renderer.touch(.ended, id: 1, at: CGPoint(x: 100, y: 100))
            _ = renderer.renderFrame(after: 0.05)
            #expect(renderer.render().items.contains { $0.text == "Step \(step)" })
        }
    }

    /// In a list's row a button of the default style is pressed from anywhere in the row, once; one of another style, or
    /// one that is disabled, is not (peakfit's exercises, whose names end long before the row's middle).
    @Test
    func aRowWithAButtonIsPressedAnywhere() {
        final class Count { var pressed: [String] = [] }
        let count = Count()
        let rows = List {
            Button("a") { count.pressed.append("a") }
            Button("b") { count.pressed.append("b") }.buttonStyle(.borderless)
            Button("c") { count.pressed.append("c") }.disabled(true)
        }
        let renderer = _HeadlessRenderer(rootView: AnyView(rows), width: 400, height: 400, touches: true)
        renderer.enableAccessibility()
        _ = renderer.render()
        var id = 1
        func press(_ x: CGFloat, _ row: Int) {
            renderer.touch(.began, id: id, at: CGPoint(x: x, y: 57 + 44 * CGFloat(row)))
            _ = renderer.renderFrame(after: 0.05)
            renderer.touch(.ended, id: id, at: CGPoint(x: x, y: 57 + 44 * CGFloat(row)))
            _ = renderer.renderFrame(after: 0.05)
            id += 1
        }
        press(45, 0)
        #expect(count.pressed == ["a"])
        press(300, 0)
        #expect(count.pressed == ["a", "a"])
        press(300, 1)
        press(300, 2)
        #expect(count.pressed == ["a", "a"])
        press(45, 1)
        #expect(count.pressed == ["a", "a", "b"])
    }
}
#endif
