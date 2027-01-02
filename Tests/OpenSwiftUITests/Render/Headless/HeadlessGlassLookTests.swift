//
//  HeadlessGlassLookTests.swift
//  OpenSwiftUITests
//
//  The look of iOS 26, where the oracle has it (motu's TwentySix, ios-apps-26 run 53251533664: iOS 26.5, an iPhone 17 Pro).

#if !canImport(Darwin)
import Foundation
@_spi(Headless) @testable import OpenSwiftUI
import OpenAttributeGraphShims
@_spi(Headless) @testable import OpenSwiftUICore
import Testing

@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessGlassLookTests {
    /// What a view draws in iOS 26's look, which is set for no longer than that: another test draws in iOS 18's.
    private func items<V: View>(_ view: V) -> [_HeadlessSnapshot.Item] {
        let before = _HeadlessLook.isGlass
        _HeadlessLook.isGlass = true
        defer { _HeadlessLook.isGlass = before }
        return _HeadlessRenderer(rootView: AnyView(view), width: 402, height: 874, scale: 3).render().items
    }

    private func text(_ text: String, in items: [_HeadlessSnapshot.Item]) throws -> [Double] {
        try #require(items.first { $0.text == text }).frame.map { Double($0) }
    }

    @Test
    func rowsAre52TallInCards16FromTheEdges() throws {
        let items = items(List {
            Section { Text("One"); Text("Two") } header: { Text("Head") } footer: { Text("Foot") }
            Section { Text("Three") }
        })
        let one = try text("One", in: items), two = try text("Two", in: items), three = try text("Three", in: items)
        #expect(one[0] == 32)
        #expect(abs(two[1] - one[1] - 52) < 0.1)
        // The header is as written; the footer's cell is 29.7 tall, and the next card 17⅓ under it.
        #expect(items.contains { $0.text == "Head" })
        #expect(abs(three[1] - two[1] - (52 + 29.7 + 17.3)) < 0.5)
        // A line a point high from the text to 16 before the card's end.
        let line = try #require(items.first { $0.kind == .fill && abs($0.frame[3] - 1) < 0.01 })
        #expect(abs(line.frame[0] - 32) < 0.1 && abs(line.frame[2] - 338) < 0.1)
    }

    @Test
    func theLookIsIOS18sUnlessAsked() throws {
        #expect(!_HeadlessLook.isGlass)
        #expect(ListMetrics.minRowHeight == 44)
    }

    @Test
    func theNamesOfIOS26Draw() throws {
        let items = items(VStack {
            GlassEffectContainer(spacing: 8) { Text("Glass").padding().glassEffect(.regular.tint(.blue).interactive(), in: .rect(cornerRadius: 12)) }
            Button("Plain glass") {}.buttonStyle(.glass)
            Button("Loud glass") {}.buttonStyle(.glassProminent)
            Button(role: .confirm) {}
            ConcentricRectangle(corners: .concentric(minimum: 8)).frame(width: 20, height: 20)
        })
        for name in ["Glass", "Plain glass", "Loud glass", "Done"] { #expect(items.contains { $0.text == name }, "\(name)") }
    }

    /// The bar's items are on glass 44 tall, and the title is under it.
    @Test
    func theNavigationBarsItemsFloat() throws {
        let items = items(NavigationStack {
            Text("Page").navigationTitle("Title").toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Edit") {} }
                ToolbarItem(placement: .topBarTrailing) { Button("Add", systemImage: "plus") {} }
            }
        })
        let edit = try text("Edit", in: items)
        #expect(abs(edit[0] - 32) < 0.5, "\(edit)")
        #expect(abs(edit[1] + edit[3] / 2 - 22) < 1, "\(edit)")
    }

    /// Four tabs on one capsule 62 tall, and the search's apart.
    @Test
    func theTabBarFloats() throws {
        let items = items(TabView {
            Tab("Home", systemImage: "house") { Text("One") }
            Tab("Stars", systemImage: "star") { Text("Two") }
            Tab(role: .search) { Text("Found") }
        })
        let home = try text("Home", in: items), stars = try text("Stars", in: items)
        #expect(stars[0] - home[0] > 70 && abs(home[1] - stars[1]) < 0.1)
        // The search is on a disc of its own at the other side, its title not drawn: the tabs are at 25 and 111, 94 wide
        // (ios-apps-26 run 53280030438).
        #expect(!items.contains { $0.text == "Search" })
        #expect(abs(home[0] + home[2] / 2 - 72) < 1 && abs(stars[0] + stars[2] / 2 - 158) < 1, "\(home) \(stars)")
    }

    /// A tab's label is its icon over its title, whatever the app draws it as.
    @Test
    func aTabsLabelHasTheBarsStyle() throws {
        struct Side: LabelStyle {
            func makeBody(configuration: Configuration) -> some View { HStack { configuration.icon; configuration.title } }
        }
        let items = items(TabView {
            Tab { Text("One") } label: { Label("Styled", systemImage: "house").labelStyle(Side()) }
            Tab { Text("Two") } label: { HStack { Text("Stacked"); Image(systemName: "star") } }
        })
        let one = try text("Styled", in: items), two = try text("Stacked", in: items)
        #expect(abs(one[1] - two[1]) < 0.1 && one[3] < 14, "\(one) \(two)")
    }

    /// An alert that is there when the app opens is as dark as the page asks to be.
    @Test
    func whatIsPresentedAtOnceIsInTheAppsScheme() throws {
        struct Scheme: View {
            @Environment(\.colorScheme) private var scheme
            var body: some View { Text(scheme == .dark ? "dark" : "light") }
        }
        struct Page: View {
            @State private var isShown = true
            var body: some View {
                Text("Page").sheet(isPresented: $isShown) { Scheme() }.preferredColorScheme(.dark)
            }
        }
        #expect(items(Page()).contains { $0.text == "dark" })
    }

    @Test
    func aSpacerPartsTheBottomToolbarsGlass() throws {
        let items = items(NavigationStack {
            Text("Page").toolbar {
                ToolbarItemGroup(placement: .bottomBar) {
                    Button("Bin") {}
                    Spacer()
                    Button("Write") {}
                }
            }
        })
        // Nothing wider than a button's capsule is at the bar.
        let wide = items.filter { $0.frame[1] > 700 && $0.frame[3] < 60 && $0.frame[2] > 100 && $0.frame[2] < 400 }
        #expect(wide.isEmpty, "\(wide.map(\.frame))")
    }

    @Test
    func animatableTakesEveryVariableButTheIgnored() {
        var value = Animated(width: 1, height: 2, angle: 3, name: "a")
        value.animatableData = AnimatablePair(4, AnimatablePair(5, 6))
        #expect(value.width == 4 && value.height == 5 && value.angle == 6)
    }

    @Test
    func typingInAnAttributedTextKeepsItsAttributes() {
        var text = AttributedString("one two")
        var selection = AttributedTextSelection(range: text.startIndex ..< text.characters.index(text.startIndex, offsetBy: 3))
        text.transformAttributes(in: &selection) { $0.link = URL(string: "https://example.com") }
        #expect(text.runs.first?.link != nil && text.runs.last?.link == nil)
        #expect(String(text[selection].characters) == "one")
    }
}

@Animatable
private struct Animated {
    var width: Double
    var height: CGFloat
    var angle = 0.0
    @AnimatableIgnored var name: String
    let constant = 1
}

private final class Focus { }

extension FocusedValues {
    @Entry fileprivate var focus: Focus?
}
#endif
