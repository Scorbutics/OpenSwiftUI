//
//  HeadlessTextInputTests.swift
//  OpenSwiftUITests

#if !canImport(Darwin)
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) import OpenSwiftUI
import Testing

private final class Form: ObservableObject {
    @Published var title = "Dog"
    @Published var note = ""
    var submitted = 0
}

private struct FormView: View {
    @ObservedObject var form: Form

    var body: some View {
        VStack {
            TextField("Title", text: $form.title).onSubmit { form.submitted += 1 }
            TextField("Note", text: $form.note, axis: .vertical)
            Text("Shown \(form.title)")
        }
    }
}

// The headless host runs a whole view graph: OpenAttributeGraph cannot yet.
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessTextInputTests {
    private func edit(_ label: String, _ renderer: _HeadlessRenderer) throws {
        _ = renderer.render()
        let id = try #require(renderer.accessibilityNodes().first { $0.label == label }?.id)
        #expect(renderer.performAccessibilityAction(on: id))
    }

    private func made(_ form: Form) -> _HeadlessRenderer {
        _HeadlessTextInput.reset()
        let renderer = _HeadlessRenderer(rootView: AnyView(FormView(form: form)), width: 390, height: 844, scale: 1)
        renderer.enableAccessibility()
        _ = renderer.render()
        return renderer
    }

    @Test
    func whatIsTypedGoesToTheFieldTapped() throws {
        let form = Form()
        let r = made(form)
        #expect(!_HeadlessTextInput.insert("lost"))
        // As the oracle reads them: a field's text; an empty one's title.
        #expect(r.accessibilityNodes().map(\.label) == ["Dog", "Note", "Shown Dog"])
        try edit("Dog", r)
        _HeadlessTextInput.insert("s")
        _HeadlessTextInput.insert("!")
        _HeadlessTextInput.deleteBackward()
        #expect(form.title == "Dogs")
        #expect(r.render().items.contains { $0.text == "Shown Dogs" })
        try edit("Note", r)
        _HeadlessTextInput.insert("a")
        _HeadlessTextInput.submit()
        _HeadlessTextInput.insert("b")
        #expect(form.note == "a\nb")
        #expect(form.title == "Dogs")
    }

    @Test
    func anEmptyFieldIsEditedByATouchWhereNothingIsDrawn() {
        _HeadlessTextInput.reset()
        let form = Form()
        form.title = ""
        let r = _HeadlessRenderer(
            rootView: AnyView(TextField("", text: Binding { form.title } set: { form.title = $0 })),
            width: 200, height: 40, touches: true
        )
        _ = r.render()
        r.touch(.began, id: 1, at: CGPoint(x: 150, y: 20))
        _ = r.renderFrame(after: 0.05)
        r.touch(.ended, id: 1, at: CGPoint(x: 150, y: 20))
        #expect(_HeadlessTextInput.insert("a"))
        #expect(form.title == "a")
    }

    @Test
    func aOneLineFieldIsSubmittedAndItsEditingEnds() throws {
        let form = Form()
        let r = made(form)
        var keyboard: [Bool] = []
        _HeadlessTextInput.onChange = { keyboard.append($0) }
        defer { _HeadlessTextInput.onChange = { _ in } }
        try edit("Dog", r)
        _HeadlessTextInput.submit()
        #expect(form.submitted == 1)
        #expect(!_HeadlessTextInput.isEditing)
        #expect(keyboard == [true, false])
        #expect(form.title == "Dog")
    }

    @Test
    func whatIsComposedIsReplacedByWhatIsCommitted() throws {
        let form = Form()
        form.title = ""
        let r = made(form)
        try edit("Title", r)
        _HeadlessTextInput.insert("n", composing: true)
        _HeadlessTextInput.insert("ni", composing: true)
        _HeadlessTextInput.insert("に")
        #expect(form.title == "に")
    }
}
#endif
