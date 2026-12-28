//
//  HeadlessStyledTextTests.swift
//  OpenSwiftUITests

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) import OpenSwiftUI
import Testing

/// Markdown in a `Text`, and an `AttributedString`'s runs, are drawn as the runs they are.
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag))
struct HeadlessStyledTextTests {
    private func dump<V: View>(_ view: V) -> String {
        String(describing: _HeadlessRenderer(rootView: AnyView(view), width: 300, scale: 1).render().items)
    }

    @Test
    func aLiteralsMarkdownIsReadAsItsRuns() {
        var bold = AttributedString("bold")
        bold.inlinePresentationIntent = .stronglyEmphasized
        #expect(dump(Text("a **bold** word")) == dump(Text(AttributedString("a ") + bold + AttributedString(" word"))))
        #expect(dump(Text("a **bold** word")) != dump(Text(verbatim: "a bold word")))
    }

    @Test
    func anArgumentsMarksAreText() {
        let name = "2 * 3 * 4"
        #expect(dump(Text("is \(name)")) == dump(Text(verbatim: "is 2 * 3 * 4")))
        #expect(dump(Text("**\(3)** left")) == dump(Text("**3** left")))
        #expect(dump(Text(verbatim: "**3**")) != dump(Text("**3**")))
    }

    @Test
    func anAttributedStringsColourIsDrawn() {
        var red = AttributedString("red")
        red.foregroundColor = .red
        #expect(dump(Text(red)) == dump(Text(verbatim: "red").foregroundColor(.red)))
        // Put in a text, it keeps it.
        #expect(dump(Text("a \(red) word")) == dump(Text(AttributedString("a ") + red + AttributedString(" word"))))
    }

    @Test(arguments: [
        ("2 * 3 * 4", "2 * 3 * 4", 1), ("snake_case_name", "snake_case_name", 1), ("***both***", "both", 1),
        (#"\*not\*"#, "*not*", 1), ("a `b*c*` d", "a b*c* d", 3), ("[site](https://example.com) now", "site now", 2),
        ("[ ] to do", "[ ] to do", 1), ("**open", "**open", 1), ("~~old~~ *new*", "old new", 3),
    ])
    func inlineSyntax(source: String, text: String, runs: Int) throws {
        let read = try AttributedString(markdown: source)
        #expect(String(read.characters) == text)
        #expect(read.runs.count == runs)
    }

    /// What a localized text says of a number agrees with it, and the addresses in it are links (motu's Twenty, ios-apps run
    /// 52254263390).
    @Test(arguments: [
        ("^[0 symbol](inflect: true)", "0 symbols"), ("^[1 box](inflect: true), ^[1 city](inflect: true)", "1 box, 1 city"),
        ("^[2 box](inflect: true), ^[2 city](inflect: true), ^[2 person](inflect: true)", "2 boxes, 2 cities, 2 people"),
        ("^[5,296 symbol](inflect: true)", "5,296 symbols"),
    ])
    func whatAgreesWithItsNumber(source: String, expected: String) {
        var environment = EnvironmentValues()
        environment.locale = Locale(identifier: "en_US")
        let text = LocalizedStringKey(source).resolve(in: environment, table: nil, bundle: nil)
        #expect(text == expected)
    }

    @Test(arguments: [
        ("write to someone@example.com today", "someone@example.com", "mailto:someone@example.com"),
        ("see https://example.org/a_b_c.", "https://example.org/a_b_c", "https://example.org/a_b_c"),
        ("see www.example.org now", "www.example.org", "http://www.example.org"),
        ("see example.org or call 555 123 4567", nil, nil),
        ("[www.example.org](https://a.b)", "www.example.org", "https://a.b"),
    ] as [(String, String?, String?)])
    func anAddressIsALink(source: String, words: String?, link: String?) throws {
        let read = try AttributedString(markdown: source)
        let found = read.runs.first { $0.link != nil }
        #expect(found.map { String(read.characters[$0.range]) } == words)
        #expect(found?.link?.absoluteString == link)
    }
}
#endif
