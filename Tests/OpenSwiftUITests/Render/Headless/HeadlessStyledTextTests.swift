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
}
#endif
