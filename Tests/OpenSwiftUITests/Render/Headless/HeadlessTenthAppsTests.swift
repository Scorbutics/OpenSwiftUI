//
//  HeadlessTenthAppsTests.swift
//  OpenSwiftUITests

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) @testable import OpenSwiftUI
import Testing

/// What the tenth unseen batch showed beside iOS (motu's ios-apps runs 52976059018 and 53030289505).
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessTenthAppsTests {
    private func items(_ view: some View) -> [_HeadlessSnapshot.Item] {
        let renderer = _HeadlessRenderer(rootView: AnyView(view), width: 402, height: 874, scale: 3)
        for _ in 0 ..< 20 { _ = renderer.renderFrame(after: 0.03) }
        return renderer.renderFrame(after: 0).items
    }

    private func top(_ text: String, _ view: some View) throws -> CGFloat {
        try #require(items(view).first { $0.text == text }).frame[1]
    }

    @ToolbarContentBuilder private var outside: some ToolbarContent {
        ToolbarItem(placement: .bottomBar) { Button("Add") {} }
        ToolbarItem(placement: .topBarTrailing) { Button("Edit") {} }
    }

    /// Its bottom items are at the window's bottom, at the start, and the app is 24½ points higher; its others are not shown.
    @Test
    func aToolbarOutsideTheNavigationIsTheWindows() throws {
        let stack = NavigationStack { Text("Page") }
        let drawn = items(stack.toolbar { outside })
        #expect(drawn.contains { $0.text == "Add" && $0.frame[0] < 20 && $0.frame[1] > 825 })
        #expect(!drawn.contains { $0.text == "Edit" })
        let up = try top("Page", stack) - top("Page", stack.toolbar { outside })
        #expect(abs(up - 24.5) < 0.4, "\(up)")
        let plain = try top("Page", Text("Page")) - top("Page", Text("Page").toolbar { outside })
        #expect(abs(plain - 24.5) < 0.4, "\(plain)")
    }

    /// Tenths' circle between two bars: 2⅓ and 3⅓ from them at 17 points, 3⅓ and 4⅓ at 22, where it is 25⅓ tall.
    @Test(arguments: [(17.0, 2.333, 19.0, 3.333), (22, 3.333, 25.333, 4.333), (34, 5, 38.667, 6)])
    func aStackCountsASymbolFromItsDrawing(_ size: Double, _ over: Double, _ height: Double, _ under: Double) throws {
        let kept = HeadlessSymbols.table
        defer { HeadlessSymbols.table = kept }
        HeadlessSymbols.table = try HeadlessSymbols.Table(json: Data("""
        {"symbols": {"probe": {"viewBox": [0, 0, 10, 10], "path": "M0 0 L10 0 L10 10 L0 10 Z",
          "sizes": [[17, 0, "medium", 19.67, 19, 15.667, 11.76, 1.33, 1, 17, 17, 19.967, 19.3, 15.667]]}}}
        """.utf8))
        let bar = Rectangle().frame(width: 50, height: 3)
        let drawn = items(VStack { bar; Image(systemName: "probe").font(.system(size: size)); bar }).filter { $0.frame[2] == 50 }
        try #require(drawn.count == 2)
        let room = drawn[1].frame[1] - drawn[0].frame[1] - 3
        #expect(abs(room - (over + height + under)) < 0.35, "\(room)")
    }

    /// Tints: a sheet of a view with an accent colour is in the app's own, of a tinted one in the tint, which a navigation
    /// makes the accent colour.
    @Test
    func aTintGoesOnInASheetAndAnAccentColorDoesNot() throws {
        let red = Color(red: 1, green: 0, blue: 0)
        func shown(_ view: some View) -> [String: Float] {
            Dictionary(items(view).compactMap { item in item.text.map { ($0, item.glyphs?.first?.color?.red ?? -1) } }) { first, _ in first }
        }
        let presenter = Text("Page").foregroundStyle(.tint).sheet(isPresented: .constant(true)) {
            VStack {
                Text("Tint").foregroundStyle(.tint)
                Text("Accent").foregroundColor(.accentColor)
                NavigationStack { Text("Inner").foregroundColor(.accentColor) }
            }
        }
        let accented = shown(presenter.accentColor(red)), tinted = shown(presenter.tint(red))
        #expect(accented["Tint"] == 0 && accented["Accent"] == 0 && accented["Inner"] == 0, "\(accented)")
        #expect(tinted["Tint"] == 1 && tinted["Accent"] == 0 && tinted["Inner"] == 1, "\(tinted)")
    }

    @Test
    func aSegmentShowsTheTitleOfItsLabel() {
        let drawn = items(Picker("Pick", selection: .constant(0)) {
            Label("One", systemImage: "circle").tag(0)
            Label("Two", systemImage: "circle").tag(1)
        }.pickerStyle(.segmented))
        #expect(drawn.contains { $0.text == "One" })
        #expect(!drawn.contains { $0.symbol == "circle" })
    }
}
#endif
