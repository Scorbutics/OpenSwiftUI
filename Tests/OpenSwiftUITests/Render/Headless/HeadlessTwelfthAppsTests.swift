//
//  HeadlessTwelfthAppsTests.swift
//  OpenSwiftUITests
//
//  What a twelfth batch of apps not seen before asked for, where the oracle's recording of them has it (motu's ios-apps
//  run 53080463807, and its own Twelfths, 53094336233, on an iPhone 16 Pro).

#if !canImport(Darwin)
import Foundation
@_spi(Headless) @testable import OpenSwiftUI
import OpenAttributeGraphShims
@_spi(Headless) @testable import OpenSwiftUICore
import Testing

@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessTwelfthAppsTests {
    private func phone<V: View>(_ view: V) -> _HeadlessRenderer {
        _HeadlessNavigation.reset()
        let safeArea = EdgeInsets(top: 62, leading: 0, bottom: 34, trailing: 0)
        var environment = EnvironmentValues()
        environment._headlessWindow = _HeadlessWindow(
            size: CGSize(width: 402, height: 874), safeArea: safeArea, statusBarHeight: 56 + 1.0 / 3
        )
        let r = _HeadlessRenderer(
            rootView: AnyView(view.environment(\.horizontalSizeClass, .compact)), width: 402, height: 874, scale: 3, safeArea: safeArea, environment: environment, touches: true
        )
        r.enableAccessibility()
        _ = r.render()
        return r
    }

    private func settle(_ r: _HeadlessRenderer) { for _ in 0 ..< 12 { _ = r.renderFrame(after: 0.1) } }

    private func frame(_ label: String, _ r: _HeadlessRenderer) -> CGRect? {
        r.accessibilityNodes().last { $0.label == label }?.frame.map { CGRect(x: $0[0], y: $0[1], width: $0[2], height: $0[3]) }
    }

    private func tap(_ at: CGPoint, _ r: _HeadlessRenderer) {
        r.touch(.began, id: 1, at: at, time: r.currentTime)
        _ = r.renderFrame(after: 0.05)
        r.touch(.ended, id: 1, at: at, time: r.currentTime)
        settle(r)
    }

    private struct Rows: View {
        var count: Int
        var top: CGFloat
        @State private var choice = 2

        var body: some View {
            Form {
                Color.clear.frame(height: top)
                Picker("People", selection: $choice) { ForEach(0 ..< count, id: \.self) { Text("\($0) people") } }
            }
        }
    }

    /// CheckSplit: the menu of a picker in a form is around its words, and a long one over a control in the upper half is at
    /// the safe area's bottom, over one in the lower half at its top.
    @Test(arguments: [(40, CGFloat(20), false), (40, 500, true), (3, 20, false)])
    func aRowsMenuIsAroundItsWords(_ row: (count: Int, top: CGFloat, isLow: Bool)) throws {
        let r = phone(Rows(count: row.count, top: row.top))
        settle(r)
        let at = try #require(r.accessibilityNodes().last { $0.label?.hasPrefix("People") == true }?.frame)
        tap(CGPoint(x: 60, y: at[1] + at[3] / 2), r)
        let first = try #require(frame("0 people", r))
        #expect(abs(first.maxX - (361 + 1.0 / 3)) < 1, "\(first)")
        if row.count == 40 { #expect(abs(first.minY - (row.isLow ? 62 : 82)) < 1, "\(first)") }
    }

    /// SwiftDataDemo: the margins of a list narrower than the phone.
    @Test(arguments: [(CGFloat(300), CGFloat(32)), (340, 36), (350, 36), (380, 40), (402, 40)])
    func aListsMarginsAreItsWidths(_ list: (width: CGFloat, text: CGFloat)) throws {
        let r = phone(List { Text("row") }.frame(width: list.width))
        settle(r)
        let item = try #require(r.render().items.first { $0.text == "row" })
        #expect(abs(item.frame[0] - (402 - list.width) / 2 - list.text) < 0.5, "\(item.frame)")
    }

    /// SwiftDataDemo: a list without rows leaves other views what they take, and has the rest.
    @Test
    func anEmptyListTakesWhatIsThere() throws {
        let r = phone(VStack(spacing: 0) { Text("over"); List([Int](), id: \.self) { Text("\($0)") }; Text("under") })
        settle(r)
        #expect(abs(try #require(frame("over", r)).minY - 62) < 1)
        #expect(abs(try #require(frame("under", r)).maxY - 840) < 1)
    }

    private struct Field: View {
        @State var text = "Lunch"
        var body: some View { TextField("Title", text: $text).frame(width: 300) }
    }

    /// dots-ios: what `UITextField.appearance()` says of the button that clears a field.
    @Test
    func aFieldHasAButtonThatClearsIt() throws {
        let before = _HeadlessTextField.clears
        defer { _HeadlessTextField.clears = before }
        #expect(frame("Clear text", phone(Field())) == nil)
        _HeadlessTextField.clears = { { _ in true } }
        let r = phone(Field())
        let button = try #require(frame("Clear text", r))
        #expect(abs(button.maxX - (351 - 5 - 1.0 / 3)) < 0.5)
        tap(CGPoint(x: button.midX, y: button.midY), r)
        #expect(frame("Clear text", r) == nil, "\(r.accessibilityNodes().compactMap(\.label))")
    }

    /// A title that opens a menu (`toolbarTitleMenu(content:)`).
    @Test
    func aTitleOpensItsMenu() throws {
        let r = phone(NavigationStack {
            Text("page").navigationTitle("Title").navigationBarTitleDisplayMode(.inline).toolbarTitleMenu { Button("Rename") {} }
        })
        settle(r)
        let title = try #require(frame("Title", r), "\(r.accessibilityNodes().compactMap(\.label))")
        tap(CGPoint(x: title.midX, y: title.midY), r)
        #expect(frame("Rename", r) != nil)
    }

    private func words<V: View>(_ view: V) -> [_HeadlessSnapshot.Glyphs] {
        let r = phone(view)
        settle(r)
        return r.render().items.flatMap { $0.glyphs ?? [] }
    }

    /// Portefeuille: Persian is read from the right, its letters joined; a word of another script keeps its place in it.
    @Test
    func wordsWrittenFromTheRightAreSetFromTheRight() throws {
        for size in [12, 17, 28] as [CGFloat] {
            let set = words(Text("روی + کلیک کن").font(.system(size: size)))
            #expect(set.sorted { $0.x < $1.x }.map(\.text) == ["کن", "کلیک", "+", "روی"], "\(size)")
        }
        let latin = words(Text("the word کلیک کن here!").font(.system(size: 17)))
        let order = latin.sorted { $0.x < $1.x }.map(\.text).joined()
        #expect(order == "thewordکنکلیکhere!", "\(order)")
    }

    /// ExpandableText (ios-apps run 52689017566): Latin words run from the left in a layout from the right.
    @Test
    func aLayoutsDirectionIsNotItsWords() {
        let set = words(Text("one two, three").environment(\.layoutDirection, .rightToLeft))
        #expect(set.sorted { $0.x < $1.x }.map(\.text).joined() == "onetwo,three")
    }

    /// Portefeuille: in a sheet the sides of a navigation bar are the phone's, elsewhere the page's.
    @Test(arguments: [false, true])
    func aSheetsLeadingItemIsAtTheLeft(_ isSheet: Bool) throws {
        let page = NavigationStack {
            Text("page").toolbar { ToolbarItem(placement: .navigationBarLeading) { Button("Close") {} } }
        }
        let r = isSheet
            ? phone(Text("under").sheet(isPresented: .constant(true)) { page }.environment(\.layoutDirection, .rightToLeft))
            : phone(page.environment(\.layoutDirection, .rightToLeft))
        settle(r)
        let close = try #require(frame("Close", r))
        #expect((close.midX < 201) == isSheet)
    }

    /// Portefeuille: an app's symbol from a drawing program has relative and shorthand commands.
    @Test
    func aSymbolsPathIsWrittenOut() {
        #expect(CustomSymbols.absolute("M1,2l3-4.5.5.5h2v-1H0z") == "M1.0 2.0 L4.0 -2.5 L4.5 -2.0 L6.5 -2.0 L6.5 -3.0 L0.0 -3.0 Z")
        #expect(CustomSymbols.absolute("m1 1c1 0 2 1 2 2s1 2 2 2zl1 1") == "M1.0 1.0 C2.0 1.0 3.0 2.0 3.0 3.0 C3.0 4.0 4.0 5.0 5.0 5.0 Z L2.0 2.0")
        // A whole circle of two arcs, its flags run together.
        let box = CGRect(x: 0, y: 0, width: 1, height: 1)
        let circle = HeadlessSymbolContents.parse(CustomSymbols.absolute("M0 50a50 50 0 10100 0a50 50 0 10-100 0Z"), from: box, to: box).boundingRect
        #expect(abs(circle.minY) < 0.1 && abs(circle.width - 100) < 0.1 && abs(circle.height - 100) < 0.1, "\(circle)")
    }
}
#endif
