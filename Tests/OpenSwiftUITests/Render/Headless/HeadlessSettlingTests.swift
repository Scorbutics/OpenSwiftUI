//
//  HeadlessSettlingTests.swift
//  OpenSwiftUITests
//
//  What a view writes to its own surroundings again, with the same values, does not have it made again.

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) import OpenSwiftUI
import Testing

// The headless host runs a whole view graph: OpenAttributeGraph cannot yet.
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessSettlingTests {
    private struct Search: View {
        @State private var query = ""

        var body: some View {
            NavigationView {
                ScrollView { ForEach(0 ..< 5, id: \.self) { Text("Row \($0)") } }.navigationTitle("Rows")
            }
            .searchable(text: $query)
        }
    }

    @Test
    func aSearchFieldWithItsKeyboardComesToRest() throws {
        _HeadlessTextInput.reset()
        _HeadlessTextInput.showsKeyboard = true
        defer {
            _HeadlessTextInput.reset()
            _HeadlessTextInput.showsKeyboard = false
        }
        let r = _HeadlessRenderer(rootView: AnyView(Search()), width: 402, height: 874, scale: 1, touches: true)
        for _ in 0 ..< 20 { _ = r.renderFrame(after: 0.05) }
        let field = try #require(r.renderFrame(after: 0.05).items.first { $0.kind == .text && $0.text == "Search" }?.frame)
        let point = CGPoint(x: field[0] + 5, y: field[1] + 5)
        r.touch(.began, id: 1, at: point, time: r.currentTime)
        _ = r.renderFrame(after: 0.05)
        r.touch(.ended, id: 1, at: point, time: r.currentTime)
        for _ in 0 ..< 20 { _ = r.renderFrame(after: 0.05) }
        #expect(_HeadlessTextInput.isEditing)
        _ = r.render()
        #expect(!r.isEndless)
    }

    private final class Count { var readers = 0 }

    private struct Around: View {
        @State private var ticks = 0
        var count: Count

        var body: some View {
            VStack(spacing: 0) {
                Button("Tick") { ticks += 1 }.frame(height: 50)
                // Written anew with each tick, and always the same.
                Reader(count: count).environment(\.layoutDirection, ticks < 0 ? .rightToLeft : .leftToRight)
                    .transformEnvironment(\.self) { $0.lineSpacing = 3 }
            }
        }
    }

    private struct Reader: View {
        var count: Count

        var body: some View {
            GeometryReader { proxy in
                let _ = count.readers += 1
                Text("\(proxy.safeAreaInsets.top) \(proxy.frame(in: .global).minX)")
            }
        }
    }

    @Test
    func aGeometryReaderUnderAnEnvironmentWrittenAgainIsNotMadeAgain() {
        let count = Count()
        let r = _HeadlessRenderer(rootView: AnyView(Around(count: count)), width: 300, height: 500, scale: 1, touches: true)
        for _ in 0 ..< 5 { _ = r.renderFrame(after: 0.05) }
        let made = count.readers
        #expect(made > 0)
        for _ in 0 ..< 3 {
            r.touch(.began, id: 1, at: CGPoint(x: 150, y: 25), time: r.currentTime)
            _ = r.renderFrame(after: 0.05)
            r.touch(.ended, id: 1, at: CGPoint(x: 150, y: 25), time: r.currentTime)
            _ = r.renderFrame(after: 0.05)
        }
        #expect(count.readers == made)
    }
}
#endif
