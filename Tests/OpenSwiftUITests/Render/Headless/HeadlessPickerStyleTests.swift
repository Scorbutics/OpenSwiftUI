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
            HStack { Text("Rest"); picker(.automatic); Text("minutes") }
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
}
#endif
