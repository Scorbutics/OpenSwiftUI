//
//  HeadlessRendererTests.swift
//  OpenSwiftUITests

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
import OpenSwiftUI
import Testing

private struct LiveSlide: View {
    var moved: Bool
    var body: some View {
        Color.red
            .frame(width: 10, height: 10)
            .offset(x: moved ? 50 : 0)
            .animation(.linear(duration: 1), value: moved)
            .frame(width: 100, alignment: .leading)
    }
}

/// Fills its safe area, and counts its appearances: a view that lost its state would count again from 1.
private struct Resized: View {
    @State private var appearances = 0
    var body: some View {
        ZStack {
            Color.red
            Text("\(appearances)")
        }
        .onAppear { appearances += 1 }
    }
}

// The headless host runs a whole view graph: OpenAttributeGraph cannot yet.
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag))
struct HeadlessRendererTests {
    private func render<V: View>(
        _ view: V,
        width: CGFloat = 100,
        height: CGFloat? = nil,
        scale: CGFloat = 2,
        safeArea: EdgeInsets = EdgeInsets()
    ) -> _HeadlessSnapshot {
        _HeadlessRenderer(rootView: AnyView(view), width: width, height: height, scale: scale, safeArea: safeArea).render()
    }

    @Test
    func resizedAViewIsLaidOutAtTheNewSizeWithItsState() throws {
        let renderer = _HeadlessRenderer(
            rootView: AnyView(Resized()), width: 100, height: 200, scale: 2,
            safeArea: EdgeInsets(top: 20, leading: 0, bottom: 10, trailing: 0)
        )
        let text = { (snapshot: _HeadlessSnapshot) in snapshot.items.first { $0.kind == .text } }
        let first = renderer.render()
        #expect(first.items.first { $0.kind == .fill }?.frame == [0, 20, 100, 170])
        #expect(text(first)?.text == "1")

        renderer.resize(width: 300, height: 150, safeArea: EdgeInsets(top: 0, leading: 0, bottom: 50, trailing: 0))
        for snapshot in [renderer.renderFrame(after: 0), renderer.render()] {
            #expect(snapshot.width == 300)
            #expect(snapshot.height == 150)
            #expect(snapshot.items.first { $0.kind == .fill }?.frame == [0, 0, 300, 100])
            let label = try #require(text(snapshot))
            #expect(label.text == "1")
            // Centred in the new safe area.
            #expect(abs(label.frame[0] + label.frame[2] / 2 - 150) <= 0.5)
            #expect(abs(label.frame[1] + label.frame[3] / 2 - 50) <= 0.5)
        }
    }

    @Test
    func fillsAndTextAreFramedTopDown() throws {
        let snapshot = render(VStack(spacing: 0) {
            Color.red.frame(height: 10)
            Text("Hello")
        })
        #expect(snapshot.width == 100)
        #expect(snapshot.scale == 2)
        let fill = try #require(snapshot.items.first { $0.kind == .fill })
        #expect(fill.frame == [0, 0, 100, 10])
        #expect(fill.color?.red == 1)
        let text = try #require(snapshot.items.first { $0.kind == .text })
        #expect(text.text == "Hello")
        #expect(text.frame[1] == 10)
        #expect(snapshot.height == 10 + text.frame[3])
        #expect(text.glyphs?.isEmpty == false)
    }

    @Test
    func textShrinksToFitDownToItsMinimumScale() throws {
        // Too wide even at half size: drawn at the minimum.
        let held = render(
            Text("Hello").font(.system(size: 100)).minimumScaleFactor(0.5).lineLimit(1).frame(width: 100, height: 200)
        )
        let heldGlyphs = try #require(held.items.first { $0.kind == .text }?.glyphs)
        #expect(heldGlyphs.first?.pointSize == 50)
        // Fits part of the way down: as large as fits.
        let fitted = render(
            Text("Hi").font(.system(size: 40)).minimumScaleFactor(0.1).lineLimit(1).frame(width: 20)
        )
        let text = try #require(fitted.items.first { $0.kind == .text })
        let size = try #require(text.glyphs?.first?.pointSize)
        #expect(size < 40 && size > 4)
        #expect(text.frame[2] <= 20)
        // No minimum scale: never shrunk.
        let unscaled = render(Text("Hello").font(.system(size: 100)).lineLimit(1).frame(width: 100))
        #expect(unscaled.items.first { $0.kind == .text }?.glyphs?.first?.pointSize == 100)
    }

    @Test
    func anAnimatedChangeIsDrawnAtItsEnd() throws {
        struct Slide: View {
            var moved: Bool
            var body: some View {
                Color.red
                    .frame(width: 10, height: 10)
                    .offset(x: moved ? 50 : 0)
                    .animation(.linear(duration: 1), value: moved)
                    .frame(width: 100, alignment: .leading)
            }
        }
        let renderer = _HeadlessRenderer(rootView: AnyView(Slide(moved: false)), width: 100)
        _ = renderer.render()
        renderer.update(rootView: AnyView(Slide(moved: true)))
        let fill = try #require(renderer.render().items.first { $0.kind == .fill })
        #expect(fill.frame[0] == 50)
    }

    @Test
    func liveFramesDrawAnAnimationOnItsWay() throws {
        let renderer = _HeadlessRenderer(rootView: AnyView(LiveSlide(moved: false)), width: 100)
        _ = renderer.render()
        #expect(renderer.nextFrameIn == nil)
        renderer.update(rootView: AnyView(LiveSlide(moved: true)))
        // A frame every tenth of a second, until the view wants no more.
        var xs: [CGFloat] = []
        var frames = 0
        repeat {
            let fill = try #require(renderer.renderFrame(after: frames == 0 ? 0 : 0.1).items.first { $0.kind == .fill })
            xs.append(fill.frame[0])
            frames += 1
        } while renderer.nextFrameIn != nil && frames < 40
        #expect(renderer.nextFrameIn == nil, "the slide comes to rest")
        #expect(xs.first == 0)
        #expect(xs.last == 50)
        #expect(zip(xs, xs.dropFirst()).allSatisfy { $0 <= $1 }, "it moves one way: \(xs)")
        // A linear second at ten frames a second: the slide drawn on its way, not only at its ends.
        #expect(xs.filter { $0 > 0 && $0 < 50 }.count >= 8, "\(xs)")
    }

    @Test
    func textSetAgainIsSetAsBefore() throws {
        func glyphs(_ text: some View) throws -> [_HeadlessSnapshot.Glyphs] {
            try #require(render(text, width: 60).items.first { $0.kind == .text }?.glyphs)
        }
        let first = try glyphs(Text("Hello world").foregroundStyle(.red))
        #expect(first.count > 1, "the words are set on more than one line")
        #expect(try glyphs(Text("Hello world").foregroundStyle(.red)) == first)
        // The same words otherwise attributed are set again, not taken from the first.
        #expect(try glyphs(Text("Hello world").foregroundStyle(.blue)).first?.color?.blue == 1)
        #expect(try glyphs(Text("Hello world").bold()).first?.weight != first.first?.weight)
    }

    @Test
    func anInsertedViewHasFinishedItsTransition() throws {
        struct Reveal: View {
            var shown: Bool
            var body: some View {
                ZStack {
                    if shown {
                        Color.blue.frame(width: 20, height: 20).transition(.opacity.combined(with: .scale(scale: 0.5)))
                    }
                }
                .frame(width: 100, height: 40)
                .animation(.snappy(duration: 0.24, extraBounce: 0.04), value: shown)
            }
        }
        let renderer = _HeadlessRenderer(rootView: AnyView(Reveal(shown: false)), width: 100)
        _ = renderer.render()
        renderer.update(rootView: AnyView(Reveal(shown: true)))
        let fill = try #require(renderer.render().items.first { $0.kind == .fill })
        #expect(fill.frame == [40, 10, 20, 20])
        #expect(fill.opacity == 1)
    }

    @Test
    func anAnimationThatNeverEndsStillRenders() throws {
        struct Pulse: View {
            @State var on = false
            var body: some View {
                Color.green
                    .frame(width: 10, height: 10)
                    .opacity(on ? 0.2 : 1)
                    .onAppear { withAnimation(.linear(duration: 1).repeatForever()) { on = true } }
            }
        }
        let snapshot = _HeadlessRenderer(rootView: AnyView(Pulse()), width: 100).render()
        #expect(snapshot.items.contains { $0.kind == .fill })
    }

    @Test
    func aGeometryReaderKeepingItsAspectRatioFitsTheWidth() throws {
        let snapshot = render(
            GeometryReader { proxy in
                Color.red
                    .frame(width: proxy.size.width / 2, height: proxy.size.height / 2)
                    .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
            }
            .aspectRatio(1, contentMode: .fit),
            width: 100
        )
        #expect(snapshot.height == 100)
        let fill = try #require(snapshot.items.first { $0.kind == .fill })
        #expect(fill.frame == [25, 25, 50, 50])
    }

    @Test
    func nestedEffectsAreInRootCoordinates() throws {
        let snapshot = render(
            Color.blue.frame(width: 20, height: 20).padding(.leading, 30).padding(.top, 5).opacity(0.5),
            width: 100
        )
        let fill = try #require(snapshot.items.first { $0.kind == .fill })
        // Centered in 100 wide: (100 - 50) / 2 + 30.
        #expect(fill.frame == [55, 5, 20, 20])
    }

    @Test
    func scrollViewClipsToItsProposalAndHugsAcross() throws {
        let snapshot = render(
            ScrollView {
                VStack(spacing: 0) {
                    Color.green.frame(width: 40, height: 300)
                }
            }
            .frame(height: 50),
            width: 100
        )
        #expect(snapshot.height == 50)
        let fill = try #require(snapshot.items.first { $0.kind == .fill })
        // Content is placed at the top, not centered in the 50 point viewport.
        #expect(fill.frame[1] == 0)
        #expect(fill.frame[3] == 300)
    }

    @Test
    func borderedButtonHasRoundedPlatter() throws {
        let snapshot = render(Button("Go") {}.buttonStyle(.bordered), width: 200)
        let platter = try #require(snapshot.items.first { $0.kind == .fill })
        #expect(platter.outline == .path)
        #expect(snapshot.items.contains { $0.text == "Go" })
    }

    @Test
    func defaultButtonIsBorderless() throws {
        let snapshot = render(Button("Go") {}, width: 200)
        #expect(!snapshot.items.contains { $0.kind == .fill })
        let label = try #require(snapshot.items.first { $0.text == "Go" })
        #expect(label.glyphs?.first?.color?.blue == 1)
    }

    @Test
    func navigationStackDrawsTheRootsLargeTitleBelowTheSafeArea() throws {
        let snapshot = render(
            NavigationStack {
                Text("Body").navigationTitle("Title")
            },
            width: 402,
            height: 874,
            safeArea: EdgeInsets(top: 62, leading: 0, bottom: 34, trailing: 0)
        )
        let title = try #require(snapshot.items.first { $0.text == "Title" })
        let glyphs = try #require(title.glyphs?.first)
        #expect(glyphs.pointSize == 34)
        #expect(abs(title.frame[1] + glyphs.baseline - (62 + 74 + 1.0 / 3)) < 0.5)
        let body = try #require(snapshot.items.first { $0.text == "Body" })
        #expect(abs(body.frame[1] - (62 + 90 + 1.0 / 3)) < 0.5)
    }

    @Test
    func sheetThatIsNotPresentedLeavesTheViewAsItIs() throws {
        struct Item: Identifiable { var id: Int }
        let snapshot = render(
            Text("Here").sheet(item: .constant(nil as Item?)) { _ in Text("Sheet") }
        )
        #expect(snapshot.items.map(\.text) == ["Here"])
    }
}

// Off Apple platforms `#Preview` type-checks its view and registers nothing, and `import OpenSwiftUI`
// brings CoreGraphics' types, as `import SwiftUI` does: an app's previews and CGFloats compile here.
#Preview("A preview") {
    Text("Hi").frame(width: CGFloat(40), height: 20)
}

#Preview {
    VStack { Text("One"); Text("Two") }
}
#endif
