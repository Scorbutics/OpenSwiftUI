//
//  HeadlessColorPickerTests.swift
//  OpenSwiftUITests

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) import OpenSwiftUI
import Testing

/// The color well as the motu oracle measures it: ApiCases
/// `ColorPicker.init(_:selection:supportsOpacity:)`, capture 50570961671.
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessColorPickerTests {
    @Test
    func theWellTrailsItsLabel() throws {
        let picker = ColorPicker("Tint", selection: .constant(Color(red: 0, green: 1, blue: 0)))
        let items = _HeadlessRenderer(rootView: AnyView(picker), width: 200, scale: 3).render().items
        let ring = try #require(items.first { $0.gradient?.kind == .angular })
        #expect(ring.frame[2] == 28 && ring.frame[3] == 28)
        #expect(abs(ring.frame[0] + 28 - 200) < 0.5)
        let label = try #require(items.first { $0.text == "Tint" })
        #expect(label.frame[0] < 1)
        let swatch = try #require(items.first { $0.color?.green == 1 && $0.color?.red == 0 })
        #expect(swatch.frame[2] == 18 && swatch.frame[3] == 18)
        // The disc is centered in the ring.
        #expect(abs(swatch.frame[0] - ring.frame[0] - 5) < 0.01)
        #expect(abs(swatch.frame[1] - ring.frame[1] - 5) < 0.01)
    }
}
#endif
