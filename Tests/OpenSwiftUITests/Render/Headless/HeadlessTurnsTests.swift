//
//  HeadlessTurnsTests.swift
//  OpenSwiftUITests

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) @testable import OpenSwiftUICore
@_spi(Headless) import OpenSwiftUI
import Testing

/// What a view changes while the run loop turns between two frames is drawn by the next one, however many
/// turns there were.
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessTurnsTests {
    private struct Asks: View {
        @State private var isAsking = false
        @State private var name = ""

        var body: some View {
            Button("open") { isAsking = true }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .alert("Name", isPresented: $isAsking) {
                    TextField("Yours", text: $name)
                    Button("Add") {}
                }
        }
    }

    /// iOS: the field of an alert is edited as the alert comes up, over a keyboard
    /// (github-contributions-ios, "Add").
    @Test
    func anAlertsFieldHasItsKeyboard() throws {
        _HeadlessTextInput.reset()
        _HeadlessTextInput.showsKeyboard = true
        defer {
            _HeadlessTextInput.showsKeyboard = false
            _HeadlessTextInput.reset()
        }
        let renderer = _HeadlessRenderer(rootView: AnyView(Asks()), width: 402, height: 874, scale: 1, touches: true)
        func frame() -> _HeadlessSnapshot {
            for _ in 0 ..< 3 { RunLoop.flushObservers() }
            return renderer.renderFrame(after: 1.0 / 60)
        }
        _ = frame()
        #expect(renderer.touch(.began, id: 0, at: CGPoint(x: 201, y: 437)))
        _ = frame()
        renderer.touch(.ended, id: 0, at: CGPoint(x: 201, y: 437))
        for _ in 0 ..< 60 { _ = frame() }
        let texts = frame().items.compactMap(\.text)
        #expect(texts.contains("Add"))
        #expect(_HeadlessTextInput.isEditing)
        #expect(texts.contains("space"))
    }
}
#endif
