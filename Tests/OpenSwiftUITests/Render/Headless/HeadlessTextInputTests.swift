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

    // MARK: - The keyboard

    /// The view on an iPhone's screen, with the keyboard shown when a field is edited.
    private func phone(_ view: some View) -> _HeadlessRenderer {
        _HeadlessTextInput.reset()
        _HeadlessTextInput.showsKeyboard = true
        _HeadlessNavigation.reset()
        let safeArea = EdgeInsets(top: 62, leading: 0, bottom: 34, trailing: 0)
        var environment = EnvironmentValues()
        environment._headlessWindow = _HeadlessWindow(
            size: CGSize(width: 402, height: 874), safeArea: safeArea, statusBarHeight: 56 + 1.0 / 3
        )
        let r = _HeadlessRenderer(
            rootView: AnyView(view.environment(\.horizontalSizeClass, .compact)), width: 402, height: 874, scale: 3, safeArea: safeArea, environment: environment
        )
        r.enableAccessibility()
        _ = r.render()
        return r
    }

    private func settle(_ r: _HeadlessRenderer) { for _ in 0 ..< 12 { _ = r.renderFrame(after: 0.1) } }

    private func y(_ label: String, _ r: _HeadlessRenderer) throws -> CGFloat {
        try #require(r.accessibilityNodes().first { $0.label == label }?.frame)[1]
    }

    @Test
    func theKeyboardPushesUpWhatItWouldCover() throws {
        defer { _HeadlessTextInput.showsKeyboard = false; _HeadlessTextInput.reset() }
        let form = Form()
        form.title = ""
        let r = phone(VStack {
            Text("top")
            Spacer()
            TextField("Low", text: Binding { form.title } set: { form.title = $0 })
        })
        let before = try y("Low", r)
        try edit("Low", r)
        settle(r)
        #expect(_HeadlessTextInput.keyboardHeight == 336)
        // The keyboard is 336 tall and the home indicator's 34 are under it.
        #expect(abs(before - (try y("Low", r)) - 302) < 0.5)
        _HeadlessTextInput.end()
        settle(r)
        #expect(abs(try y("Low", r) - before) < 0.5)
    }

    @Test
    func aFieldTheKeyboardCoversIsScrolledIntoView() throws {
        defer { _HeadlessTextInput.showsKeyboard = false; _HeadlessTextInput.reset() }
        let r = phone(ScrollView {
            VStack(spacing: 0) {
                ForEach(0 ..< 14, id: \.self) { Text("line \($0)").frame(height: 50) }
                TextField("Deep", text: .constant(""))
                ForEach(20 ..< 40, id: \.self) { Text("line \($0)").frame(height: 50) }
            }
        })
        #expect(try y("Deep", r) > 700)
        try edit("Deep", r)
        settle(r)
        #expect(try y("Deep", r) < 538)
        #expect(try y("Deep", r) > 400)
    }

    private struct Focused: View {
        @State private var one = ""
        @State private var two = ""
        @FocusState private var focus: Int?

        var body: some View {
            VStack {
                TextField("One", text: $one).focused($focus, equals: 1).onSubmit { focus = 2 }
                TextField("Two", text: $two).focused($focus, equals: 2)
                Text("focus \(focus.map(String.init) ?? "none")")
                Button("Let go") { focus = nil }
            }
            .onAppear { focus = 1 }
        }
    }

    @Test
    func theFocusIsWhereTheEditingIs() throws {
        defer { _HeadlessTextInput.reset() }
        _HeadlessTextInput.reset()
        let r = _HeadlessRenderer(rootView: AnyView(Focused()), width: 402, height: 874, scale: 1)
        r.enableAccessibility()
        settle(r)
        #expect(_HeadlessTextInput.insert("x"))
        settle(r)
        #expect(r.accessibilityNodes().contains { $0.label == "focus 1" })
        _HeadlessTextInput.submit()
        settle(r)
        #expect(r.accessibilityNodes().contains { $0.label == "focus 2" })
        #expect(_HeadlessTextInput.isEditing)
        try edit("Let go", r)
        settle(r)
        #expect(r.accessibilityNodes().contains { $0.label == "focus none" })
        #expect(!_HeadlessTextInput.isEditing)
    }

    @Test
    func aFormattedValueIsReadWhenItsEditingEnds() throws {
        defer { _HeadlessTextInput.reset() }
        _HeadlessTextInput.reset()
        var number = 4
        let r = _HeadlessRenderer(
            rootView: AnyView(TextField("Number", value: Binding { number } set: { number = $0 }, format: .number)),
            width: 402, height: 80, scale: 1
        )
        r.enableAccessibility()
        try edit("4", r)
        _HeadlessTextInput.insert("2")
        _HeadlessTextInput.submit()
        #expect(number == 42)
    }

    private struct Welcomed: View {
        @State private var isWelcome = true
        @State private var text = ""

        var body: some View {
            NavigationStack {
                TextField("Name", text: $text)
                    .navigationTitle(isWelcome ? "New" : "Known")
                    .toolbar {
                        ToolbarItem { Text(isWelcome ? "a" : "b") }
                        ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { text = "done" } }
                    }
                    .sheet(isPresented: $isWelcome) { Button("Continue") { withAnimation { isWelcome = false } } }
            }
        }
    }

    @Test
    func aToolbarIsOnTheKeyboardAndASheetBesideItCloses() throws {
        defer { _HeadlessTextInput.showsKeyboard = false; _HeadlessTextInput.reset() }
        let r = phone(Welcomed())
        settle(r)
        try edit("Continue", r)
        settle(r)
        #expect(!r.accessibilityNodes().contains { $0.label == "Continue" || $0.label == "Done" })
        try edit("Name", r)
        settle(r)
        #expect(_HeadlessTextInput.keyboardHeight == 380)
        #expect(abs(try y("Done", r) - 504) < 10)
        try edit("Done", r)
        settle(r)
        #expect(r.accessibilityNodes().contains { $0.label == "done" })
    }

    // MARK: - Search and links

    private struct Searched: View {
        @State private var text = ""

        var body: some View {
            NavigationStack {
                List(["apple", "banana"].filter { text.isEmpty || $0.contains(text) }, id: \.self) { Text($0) }
                    .navigationTitle("Fruit")
                    .searchable(text: $text, prompt: "find")
            }
        }
    }

    @Test
    func aSearchTakesTheTitlesPlaceUntilItIsCancelled() throws {
        defer { _HeadlessTextInput.showsKeyboard = false; _HeadlessTextInput.reset() }
        let r = phone(Searched())
        let row = try y("apple", r)
        try edit("find", r)
        settle(r)
        #expect(!r.accessibilityNodes().contains { $0.label == "Fruit" })
        #expect(try y("apple", r) < row - 90)
        _HeadlessTextInput.insert("ban")
        settle(r)
        #expect(!r.accessibilityNodes().contains { $0.label == "apple" })
        try edit("Cancel", r)
        settle(r)
        #expect(r.accessibilityNodes().contains { $0.label == "Fruit" })
        #expect(abs(try y("apple", r) - row) < 0.5)
    }

    /// The oracle's keyboard goes as a page comes over the field it is for (ios-apps run 52427408436, Cronica).
    @Test
    func aPageOverTheFieldPutsTheKeyboardAway() throws {
        defer { _HeadlessTextInput.showsKeyboard = false; _HeadlessTextInput.reset() }
        let r = phone(NavigationStack {
            VStack {
                TextField("Name", text: .constant(""))
                NavigationLink("Go") { Text("There") }
            }
        })
        try edit("Name", r)
        settle(r)
        #expect(_HeadlessTextInput.isEditing)
        try edit("Go", r)
        settle(r)
        #expect(r.accessibilityNodes().contains { $0.label == "There" })
        #expect(!_HeadlessTextInput.isEditing)
        #expect(!r.accessibilityNodes().contains { $0.label == "space" })
    }

    @Test
    func aRowOpensItsLinkUnlessTheLinkIsHidden() throws {
        let r = phone(NavigationStack {
            List {
                ZStack { Text("hidden"); NavigationLink(destination: Text("opened hidden")) { EmptyView() }.hidden() }
                ZStack { Text("clear"); NavigationLink(destination: Text("opened clear")) { EmptyView() }.opacity(0) }
            }
        })
        defer { _HeadlessTextInput.showsKeyboard = false }
        let hidden = try #require(r.accessibilityNodes().first { $0.label == "hidden" }?.id)
        _ = r.performAccessibilityAction(on: hidden)
        settle(r)
        #expect(!r.accessibilityNodes().contains { $0.label == "opened hidden" })
        try edit("clear", r)
        settle(r)
        #expect(r.accessibilityNodes().contains { $0.label == "opened clear" })
    }
}
#endif
