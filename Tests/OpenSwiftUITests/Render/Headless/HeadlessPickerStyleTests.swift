//
//  HeadlessPickerStyleTests.swift
//  OpenSwiftUITests

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) import OpenSwiftUI
import Testing

/// The phone's other picker styles: each one's options, and where they are.
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag))
struct HeadlessPickerStyleTests {
    private func texts<V: View>(_ view: V) -> [String] {
        let renderer = _HeadlessRenderer(rootView: AnyView(view), width: 390, height: 844, scale: 1)
        renderer.enableAccessibility()
        _ = renderer.render()
        return renderer.accessibilityNodes().compactMap(\.label).flatMap { $0.components(separatedBy: ", ") }.filter { !$0.isEmpty }
    }

    private func picker<S: PickerStyle>(_ style: S) -> some View {
        Picker("Fruit", selection: .constant(2)) {
            Text("Apple").tag(1)
            Text("Pear").tag(2)
            Text("Plum").tag(3)
        }
        .pickerStyle(style)
    }

    // Drawn one under the other; announced by the selected one alone (iOS's date wheels in Milestones, motu's
    // recording 51697257631: "December", "25", "2026").
    @Test
    func aWheelShowsTheOptionsAroundTheSelectedOne() throws {
        for style in [AnyView(picker(.wheel)), AnyView(picker(.inline))] {
            let renderer = _HeadlessRenderer(rootView: style, width: 390, height: 844, scale: 1)
            let rows = renderer.render().items.filter { $0.text != nil }.sorted { $0.frame[1] < $1.frame[1] }
            #expect(rows.compactMap(\.text) == ["Apple", "Pear", "Plum"])
            let said = texts(style)
            #expect(said.contains("Pear") && !said.contains("Apple") && !said.contains("Plum"))
        }
    }

    // KnotClock's settings on iOS (motu's recording, run 51817837496): what a loop leaves out is no option.
    @Test
    func aSegmentedPickerHasTheOptionsItsLoopMakes() throws {
        enum Size: String, CaseIterable, Identifiable { case hide, tiny, small, full; var id: String { rawValue } }
        let view = Form {
            Picker("Size", selection: .constant(Size.full)) {
                ForEach(Size.allCases) { size in
                    if size != .hide { Text(size.rawValue).tag(size) }
                }
            }
            .pickerStyle(.segmented)
        }
        let renderer = _HeadlessRenderer(rootView: AnyView(view), width: 390, height: 844, scale: 1)
        let shown = renderer.render().items.filter { $0.text != nil }.sorted { $0.frame[0] < $1.frame[0] }.compactMap(\.text)
        #expect(shown == ["tiny", "small", "full"])
    }

    @Test
    func aNavigationLinkPickerShowsItsLabelAndTheSelectedOption() {
        let all = texts(NavigationStack { picker(.navigationLink) })
        #expect(all.contains("Fruit") && all.contains("Pear") && !all.contains("Plum"))
    }

    private func drawn<V: View>(_ view: V) -> [String: CGFloat] {
        let renderer = _HeadlessRenderer(rootView: AnyView(view), width: 390, height: 844, scale: 1)
        return Dictionary(renderer.render().items.compactMap { item in item.text.map { ($0, item.frame[0]) } }) { a, _ in a }
    }

    // Among other things in a row the option alone is the button (motu's Ninths, ios-apps run 52140002974: 34.33 high
    // from 12 before its text, in a row 58.67 high; without a label no higher than a text's row).
    @Test
    func aMenuPickerBesideAnotherTextInARowIsAButton() throws {
        let view = List {
            HStack { Text("Rest"); Picker("", selection: .constant(2)) { Text("Apple").tag(1); Text("Pear").tag(2) }; Text("minutes") }
            HStack { Text("Alone"); picker(.automatic).labelsHidden() }
            Text("plain")
        }
        let renderer = _HeadlessRenderer(rootView: AnyView(view), width: 402, height: 844, scale: 3)
        renderer.enableAccessibility()
        _ = renderer.render()
        let nodes = renderer.accessibilityNodes()
        func frame(_ label: String, _ n: Int = 0) throws -> CGRect {
            let f = try #require(nodes.filter { $0.label == label }.dropFirst(n).first?.frame)
            return CGRect(x: f[0], y: f[1], width: f[2], height: f[3])
        }
        let button = try frame("Pear"), alone = try frame("Pear", 1), rest = try frame("Rest"), minutes = try frame("minutes"), text = try frame("Alone")
        #expect(abs(button.height - 34.33) < 0.4 && abs(button.maxX + 8 - minutes.minX) < 0.4)
        #expect(abs(rest.midY - button.midY - 1.17) < 0.4)
        #expect(abs(alone.height - 34.33) < 0.4 && abs(alone.minX - 8 - text.maxX) < 0.4)
        #expect(abs(text.midY - rest.midY - 51.33) < 0.4)
    }

    // In a row the picker is the row: its label leading, the selected option trailing.
    @Test
    func aMenuPickerInAListShowsItsLabel() throws {
        for style in [AnyView(picker(.automatic)), AnyView(picker(.menu))] {
            let at = drawn(List { style })
            #expect(try #require(at["Fruit"]) < 60)
            #expect(try #require(at["Pear"]) > 250)
        }
        #expect(drawn(picker(.menu))["Pear"] != nil)
    }

    /// A screen that loads, then shows what it loaded.
    private struct Loading: View {
        @State private var isLoaded = false

        var body: some View {
            NavigationStack {
                Group {
                    if isLoaded { Text("Loaded") } else { Text("Loading") }
                }
                .toolbar { ToolbarItem(placement: .principal) { Text("Middle") } }
            }
            .onAppear { isLoaded = true }
        }
    }

    // The other branch gives the bar its item again: that one is drawn, not the one taken down.
    @Test
    func aBarKeepsItsItemWhenTheContentIsAnother() {
        let renderer = _HeadlessRenderer(rootView: AnyView(Loading()), width: 390, height: 844, scale: 1)
        var texts: [String] = []
        for _ in 0 ..< 5 { texts = renderer.render().items.compactMap(\.text) }
        #expect(texts.contains("Loaded") && texts.contains("Middle"))
    }

    // A bar shows a label's icon alone, and a principal item in the place of the title.
    @Test
    func aBarShowsIconsAndItsPrincipalItem() {
        let bar = NavigationStack {
            Text("Page")
                .navigationTitle("Title")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .principal) { Text("Middle") }
                    ToolbarItem { NavigationLink { Text("Next") } label: { Label("Settings", systemImage: "gearshape") } }
                }
        }
        let at = drawn(bar)
        #expect(at["Middle"] != nil && at["Title"] == nil && at["Settings"] == nil)
        #expect(texts(bar).contains("Settings"))
    }

    @Test
    func anInlinePickerInAListIsARowPerOption() {
        let all = texts(List { picker(.inline) })
        #expect(["Apple", "Pear", "Plum"].allSatisfy(all.contains))
    }

    // motu's Pickers, run 52685343949: a menu is around the chosen words, 16 past them at each side and 12 from them,
    // under a control in the window's upper half and over one in its lower, its rows in their order either way.
    @Test
    func aPickersMenuIsAroundItsChosenWords() throws {
        func open(_ alignment: Alignment) throws -> (chosen: CGRect, rows: [CGRect]) {
            let view = picker(.menu).padding(41).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
            let renderer = _HeadlessRenderer(rootView: AnyView(view), width: 402, height: 874, scale: 3, touches: true)
            func frames(_ text: String) -> [CGRect] {
                renderer.renderFrame(after: 0.5).items.filter { $0.text == text }.map { CGRect(x: $0.frame[0], y: $0.frame[1], width: $0.frame[2], height: $0.frame[3]) }
            }
            let chosen = try #require(frames("Pear").first)
            renderer.touch(.began, id: 1, at: CGPoint(x: chosen.midX, y: chosen.midY))
            _ = renderer.renderFrame(after: 0.05)
            renderer.touch(.ended, id: 1, at: CGPoint(x: chosen.midX, y: chosen.midY))
            // It grows from its control.
            for _ in 0 ..< 60 { _ = renderer.renderFrame(after: 0.02) }
            return (chosen, try ["Apple", "Pear", "Plum"].map { try #require(frames($0).last) })
        }
        // A row's words are 32 from its menu's side and in the middle of its 43⅔.
        let row = 43 + 2.0 / 3
        let (upper, under) = try open(.topLeading)
        #expect(under[0].minY < under[1].minY && under[1].minY < under[2].minY)
        #expect(abs(under[0].midY - row / 2 - upper.maxY - 12) < 1.5, "\(upper) \(under)")
        #expect(abs(under[0].minX - 32 - (upper.minX - 16)) < 1.5, "\(upper) \(under)")
        let (lower, over) = try open(.bottomTrailing)
        #expect(over[0].minY < over[1].minY && over[1].minY < over[2].minY)
        #expect(abs(over[2].midY + row / 2 - lower.minY + 12) < 1.5, "\(lower) \(over)")
        // A control that ends at 361 has its menu end at 348⅓: past its words, not its arrows.
        #expect(abs(over[0].minX - 32 + 250 - (348 + 1.0 / 3)) < 1.5, "\(lower) \(over)")
    }
}
#endif
