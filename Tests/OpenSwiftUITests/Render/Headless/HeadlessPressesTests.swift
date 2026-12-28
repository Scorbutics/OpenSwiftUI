//
//  HeadlessPressesTests.swift
//  OpenSwiftUITests

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) import OpenSwiftUI
import Testing

private struct Rows: View {
    @State private var said = "nothing"
    var body: some View {
        VStack(spacing: 0) {
            Text("Said \(said)")
            List {
                Text("Swiped")
                    .swipeActions {
                        Button("Delete", role: .destructive) { said = "deleted" }
                        Button("Flag") { said = "flagged" }
                    }
                    .swipeActions(edge: .leading) { Button("Pin") { said = "pinned" } }
                Text("Pressed").contextMenu { Button("Copy") { said = "copied" } }
                Text("Counted").badge(3)
            }
        }
    }
}

private struct Moved: View {
    var isEdited: Bool
    @State private var names = ["Ash", "Beech", "Cedar"]

    var body: some View {
        VStack(spacing: 0) {
            Text(names.joined())
            List { ForEach(names, id: \.self) { Text($0) }.onMove { names.move(fromOffsets: $0, toOffset: $1) } }
                .environment(\.editMode, .constant(isEdited ? .active : .inactive))
        }
    }
}

private struct Selected: View {
    @State private var one: String?

    var body: some View {
        VStack(spacing: 0) {
            Text("Has \(one ?? "none")")
            List(["Ash", "Beech"], id: \.self, selection: $one) { Text($0) }
                .contextMenu(forSelectionType: String.self) { names in Button("Water \(names.joined())") { one = nil } }
        }
    }
}

private struct Opened: View {
    @State private var day = Date(timeIntervalSinceReferenceDate: 0)
    @State private var color = Color(red: 0, green: 1, blue: 0)

    var body: some View {
        VStack {
            Text(day.timeIntervalSinceReferenceDate == 0 ? "First day" : "Another day")
            DatePicker("Day", selection: $day, displayedComponents: .date)
            ColorPicker("Tint", selection: $color)
            ShareLink("Send", item: "Words")
        }
        .environment(\.locale, Locale(identifier: "en_US"))
        .environment(\.timeZone, TimeZone(identifier: "UTC")!)
    }
}

/// What a finger does to the controls of motu's Presses and Paints, as iOS (ios-apps runs 52182320451, 52184047455 and
/// 52186709496).
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessPressesTests {
    private func renderer(_ view: some View) -> _HeadlessRenderer {
        let renderer = _HeadlessRenderer(rootView: AnyView(view), width: 400, height: 800, touches: true)
        settle(renderer)
        return renderer
    }

    private func settle(_ renderer: _HeadlessRenderer) {
        for _ in 0 ..< 60 { _ = renderer.renderFrame(after: 0.03) }
    }

    private func texts(_ renderer: _HeadlessRenderer) -> [String] { renderer.renderFrame(after: 0).items.compactMap(\.text) }

    /// A finger on the drawn text, that waits there and then goes.
    private func finger(on text: String, waits: Double = 0, goes: CGSize = .zero, in renderer: _HeadlessRenderer) throws {
        let item = try #require(renderer.renderFrame(after: 0).items.last { $0.text == text }, "no \(text) in \(texts(renderer))")
        drag(from: CGPoint(x: item.frame[0] + item.frame[2] / 2, y: item.frame[1] + item.frame[3] / 2), waits: waits, goes: goes, in: renderer)
    }

    private func drag(from point: CGPoint, waits: Double = 0, goes: CGSize = .zero, in renderer: _HeadlessRenderer) {
        renderer.touch(.began, id: 1, at: point)
        _ = renderer.renderFrame(after: 0.05)
        // A gesture's own waits are on the system's clock.
        let end = Date(timeIntervalSinceNow: waits)
        while Date() < end {
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02))
            _ = renderer.renderFrame(after: 0.02)
        }
        // Nor is a finger quite still.
        if waits > 0 { renderer.touch(.moved, id: 1, at: point) }
        var last = point
        if goes != .zero {
            for step in 1 ... 10 {
                last = CGPoint(x: point.x + goes.width * CGFloat(step) / 10, y: point.y + goes.height * CGFloat(step) / 10)
                renderer.touch(.moved, id: 1, at: last)
                _ = renderer.renderFrame(after: 0.03)
            }
        }
        renderer.touch(.ended, id: 1, at: last)
        settle(renderer)
    }

    @Test
    func aSwipedRowShowsItsActions() throws {
        let renderer = renderer(Rows())
        #expect(!texts(renderer).contains("Flag"))
        try finger(on: "Swiped", goes: CGSize(width: -100, height: 0), in: renderer)
        try finger(on: "Flag", in: renderer)
        #expect(texts(renderer).contains("Said flagged"), "\(texts(renderer))")
        try finger(on: "Swiped", goes: CGSize(width: 100, height: 0), in: renderer)
        try finger(on: "Pin", in: renderer)
        #expect(texts(renderer).contains("Said pinned"), "\(texts(renderer))")
    }

    @Test
    func aLongPressOpensAContextMenu() throws {
        let renderer = renderer(Rows())
        try finger(on: "Pressed", in: renderer)
        #expect(texts(renderer).contains("3") && !texts(renderer).contains("Copy"))
        try finger(on: "Pressed", waits: 0.8, in: renderer)
        try finger(on: "Copy", in: renderer)
        #expect(texts(renderer).contains("Said copied"), "\(texts(renderer))")
        #expect(!texts(renderer).contains("Copy"))
    }

    /// By its handle, at the row's end.
    @Test
    func aRowIsCarriedToAnotherPlace() throws {
        let renderer = renderer(Moved(isEdited: true))
        let row = try #require(renderer.renderFrame(after: 0).items.last { $0.text == "Ash" }).frame
        drag(from: CGPoint(x: 362, y: row[1] + row[3] / 2), goes: CGSize(width: 0, height: 60), in: renderer)
        #expect(texts(renderer).contains("BeechAshCedar"), "\(texts(renderer))")
    }

    /// By a finger that waits on it, where the list is not edited (Files, run 52195068758).
    @Test
    func aRowHeldIsCarriedToo() throws {
        let renderer = renderer(Moved(isEdited: false))
        try finger(on: "Ash", waits: 0.8, in: renderer)
        #expect(texts(renderer).contains("AshBeechCedar"))
        try finger(on: "Ash", waits: 0.8, goes: CGSize(width: 0, height: 60), in: renderer)
        #expect(texts(renderer).contains("BeechAshCedar"), "\(texts(renderer))")
        // The next finger moves nothing.
        try finger(on: "Ash", goes: CGSize(width: 0, height: 60), in: renderer)
        #expect(texts(renderer).contains("BeechAshCedar"), "\(texts(renderer))")
    }

    @Test
    func aTouchedRowIsSelectedAndHasItsListsMenu() throws {
        let renderer = renderer(Selected())
        try finger(on: "Beech", in: renderer)
        #expect(texts(renderer).contains("Has Beech"), "\(texts(renderer))")
        try finger(on: "Beech", waits: 0.8, in: renderer)
        try finger(on: "Water Beech", in: renderer)
        #expect(texts(renderer).contains("Has none"), "\(texts(renderer))")
    }

    @Test
    func aCompactDateOpensItsCalendar() throws {
        let renderer = renderer(Opened())
        try finger(on: "Jan 1, 2001", in: renderer)
        try finger(on: "17", in: renderer)
        #expect(texts(renderer).contains("Another day"), "\(texts(renderer))")
    }

    @Test
    func aColorWellOpensItsSheet() throws {
        let renderer = renderer(Opened())
        let well = try #require(renderer.renderFrame(after: 0).items.first { $0.gradient?.kind == .angular }).frame
        drag(from: CGPoint(x: well[0] + 14, y: well[1] + 14), in: renderer)
        try finger(on: "Sliders", in: renderer)
        #expect(texts(renderer).contains("00FF00"), "\(texts(renderer))")
    }

    @Test
    func whatIsSharedIsCopied() throws {
        var copied: [Any] = []
        let before = _HeadlessSharing.copy
        _HeadlessSharing.copy = { copied = $0 }
        defer { _HeadlessSharing.copy = before }
        let renderer = renderer(Opened())
        try finger(on: "Send", in: renderer)
        try finger(on: "Copy", in: renderer)
        #expect(copied.first as? String == "Words")
        #expect(!texts(renderer).contains("Copy"))
    }
}
#endif
