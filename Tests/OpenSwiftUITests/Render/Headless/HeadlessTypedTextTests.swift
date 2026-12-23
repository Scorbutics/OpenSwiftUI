//
//  HeadlessTypedTextTests.swift
//  OpenSwiftUITests
//
//  Text typed into fields, and text and images drawn in a Canvas.

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) import OpenSwiftUI
import Testing

private struct Form: View {
    @State private var title = ""
    @State private var amount = 1.5
    @State private var secret = ""
    @State private var committed = 0

    var body: some View {
        VStack {
            TextField("Title", text: $title, onEditingChanged: { _ in }, onCommit: { committed += 1 })
            TextField("Amount", value: $amount, format: .number)
            SecureField("Secret", text: $secret)
            TextEditor(text: $title)
            Text(verbatim: "\(title) \(amount) \(secret) \(committed)")
            Button("Not a field") {}
        }
    }
}

private struct BoxedStyle: TextFieldStyle {
    func _body(configuration: TextField<Self._Label>) -> some View {
        HStack {
            Text("Box")
            configuration
        }
    }
}

private struct Searching: View {
    @State private var query = ""
    @State private var searches = 0

    var body: some View {
        NavigationStack {
            Text(verbatim: "found \(query) \(searches)")
                .searchable(text: $query)
                .onSubmit(of: .search) { searches += 1 }
        }
    }
}

private struct Submitted: View {
    @State private var name = ""
    @State private var submitted = 0
    var blocks: Bool

    var body: some View {
        VStack {
            TextField("Name", text: $name)
                .textFieldStyle(BoxedStyle())
                .submitScope(blocks)
            Text(verbatim: "\(name) \(submitted)")
        }
        .onSubmit { submitted += 1 }
    }
}

@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessTypedTextTests {
    private func renderer(_ view: some View) -> _HeadlessRenderer {
        let renderer = _HeadlessRenderer(rootView: AnyView(view), width: 300, height: 400, scale: 1)
        renderer.enableAccessibility()
        _ = renderer.render()
        return renderer
    }

    /// A stack's search field takes a text, and searches for it.
    @Test
    func aSearchFieldIsTypedIn() throws {
        let renderer = renderer(Searching())
        let field = try #require(renderer.accessibilityNodes().first { $0.editable == true }?.id)
        #expect(renderer.type("pear", into: field))
        _ = renderer.render()
        #expect(renderer.accessibilityNodes().contains { $0.label == "found pear 1" })
    }

    /// An app's own style draws around the field, which still takes text; a submit scope keeps what is submitted in it.
    @Test(arguments: [(false, "Ada 1"), (true, "Ada 0")])
    func aFieldInAnAppsStyleIsTypedInAndSubmits(blocks: Bool, shown: String) throws {
        let renderer = renderer(Submitted(blocks: blocks))
        #expect(renderer.render().items.contains { $0.text == "Box" })
        let field = try #require(renderer.accessibilityNodes().first { $0.editable == true }?.id)
        #expect(renderer.type("Ada", into: field))
        _ = renderer.render()
        #expect(renderer.accessibilityNodes().contains { $0.label == shown })
    }

    @Test
    func aTypedTextIsTheFieldsBindings() throws {
        let renderer = renderer(Form())
        // By their order: a field is read as its text once it has one.
        func field(_ label: String) throws -> Int {
            let fields = renderer.accessibilityNodes().filter { $0.editable == true }
            return try #require(fields[["Title", "Amount", "Secret"].firstIndex(of: label)!].id)
        }
        #expect(renderer.type("Lunch", into: try field("Title")))
        _ = renderer.render()
        #expect(renderer.type("12", into: try field("Amount")))
        _ = renderer.render()
        // What is not a number leaves the value as it was.
        #expect(renderer.type("twelve", into: try field("Amount")))
        _ = renderer.render()
        #expect(renderer.type("abc", into: try field("Secret")))
        _ = renderer.render()
        #expect(renderer.accessibilityNodes().contains { $0.label == "Lunch 12.0 abc 1" })
    }

    @Test
    func aFieldIsEditableAndAButtonIsNot() throws {
        let renderer = renderer(Form())
        let nodes = renderer.accessibilityNodes()
        let field = try #require(nodes.first { $0.label == "Title" })
        let button = try #require(nodes.first { $0.label == "Not a field" })
        #expect(field.editable == true)
        #expect(button.editable == nil)
        #expect(!renderer.type("x", into: button.id))
    }

    @Test
    func aCanvasDrawsText() throws {
        let renderer = renderer(Canvas { context, size in
            context.opacity = 0.5
            context.draw(Text("Drawn").foregroundColor(.red), at: CGPoint(x: size.width / 2, y: 50))
        })
        let item = try #require(renderer.render().items.first { $0.kind == .text })
        #expect(item.text == "Drawn")
        #expect(item.opacity == 0.5)
        // Its centre is at the point.
        #expect(abs(item.frame[0] + item.frame[2] / 2 - 150) < 1)
        #expect(abs(item.frame[1] + item.frame[3] / 2 - 50) < 1)
    }

    @Test
    func aTextIsMeasuredInAFont() {
        let one = _HeadlessText.size(of: Text("Drawn").font(.system(size: 10)), in: CGSize(width: 1000, height: 1000))
        let two = _HeadlessText.size(of: Text("Drawn").font(.system(size: 20)), in: CGSize(width: 1000, height: 1000))
        #expect(one.width > 0 && two.width > one.width * 1.7)
        let metrics = _HeadlessText.metrics(of: .system(size: 20))
        #expect(metrics.ascent > metrics.capHeight && metrics.capHeight > 0 && metrics.descent > 0)
    }
}
#endif
