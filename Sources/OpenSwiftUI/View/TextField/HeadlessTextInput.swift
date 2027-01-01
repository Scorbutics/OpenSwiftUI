//
//  HeadlessTextInput.swift
//  OpenSwiftUI
//
//  Status: WIP. What an iPhone's keyboard does to the field being edited, for a host with no UIKit: a
//  field tapped takes the text the host sends, at its end (the caret is not moved, nothing is selected),
//  until another field is tapped, a one-line field is submitted, or the app ends the editing.

public import OpenSwiftUICore
public import Foundation

/// The keyboard, as the host has it.
@_spi(Headless)
@MainActor
public enum _HeadlessTextInput {
    /// The field being edited.
    struct Field {
        let id: Int
        var text: Binding<String>
        var isMultiline: Bool
        /// Whether a submission ends the editing: SwiftUI's fields', not UIKit's, which resign when their owner says.
        var endsOnSubmit = true
        var submit: () -> Void
        var ended: () -> Void
    }

    static var field: Field?
    private static var nextID = 0
    /// What an input method is still composing: the end of the field's text, replaced by what comes next.
    private static var composing = ""

    /// Told when a field begins to be edited (the keyboard comes up), and when none is any more.
    public static var onChange: (_ isEditing: Bool) -> Void = { _ in }

    /// Whether the renderer draws a keyboard under the field that is edited, which the app keeps clear of. A host
    /// with a keyboard of its own (a phone's browser) leaves it out.
    public static var showsKeyboard: Bool {
        get { HeadlessKeyboard.isShown }
        set { HeadlessKeyboard.isShown = newValue }
    }

    /// How tall the keyboard drawn is; 0 with none.
    public internal(set) static var keyboardHeight: CGFloat = 0

    /// Whether the app wants a keyboard: a field is being edited.
    public static var isEditing: Bool { field != nil }

    private static var toldHeight: CGFloat = 0
    /// When a field last began to be edited.
    static var begun = Date.distantPast

    static func makeID() -> Int { nextID += 1; return nextID }

    static func begin(_ next: Field) {
        guard field?.id != next.id else { return }
        let wasEditing = isEditing
        composing = ""
        begun = Date()
        let last = field
        field = next
        last?.ended()
        // Another keyboard, as tall as another, is told too.
        if !wasEditing || keyboardHeight != toldHeight { onChange(true) }
        toldHeight = keyboardHeight
    }

    /// Ends the editing, as the field resigning first responder does.
    public static func end() {
        guard let last = field else { return }
        composing = ""
        field = nil
        last.ended()
        keyboardHeight = 0
        onChange(false)
    }

    /// Text typed: committed, or still being composed. False when no field is edited.
    @discardableResult
    public static func insert(_ text: String, composing isComposing: Bool = false) -> Bool {
        guard let field else { return false }
        var value = field.text.wrappedValue
        if !composing.isEmpty, value.hasSuffix(composing) { value.removeLast(composing.count) }
        composing = isComposing ? text : ""
        field.text.wrappedValue = value + text
        return true
    }

    /// The delete key: the last character.
    @discardableResult
    public static func deleteBackward() -> Bool {
        guard let field else { return false }
        composing = ""
        var value = field.text.wrappedValue
        if value.isEmpty { return true }
        value.removeLast()
        field.text.wrappedValue = value
        return true
    }

    /// The return key: a new line in a field that grows vertically; a one-line field is submitted.
    @discardableResult
    public static func submit() -> Bool {
        guard let field else { return false }
        if field.isMultiline { return insert("\n") }
        if field.endsOnSubmit { end() }
        field.submit()
        return true
    }

    /// Forgets the field, with nothing told (a new app).
    public static func reset() {
        field = nil
        composing = ""
        #if !canImport(Darwin)
        HeadlessKeyboardView.passwords = []
        #endif
    }
}

#if !canImport(Darwin)
/// Makes a view a field the keyboard can edit: a tap on it begins, and so does `isEditing` set by who owns it.
struct HeadlessEditing: ViewModifier {
    var text: Binding<String>
    var isMultiline = false
    var endsOnSubmit = true
    var isSecret = false
    @Binding var isEditing: Bool
    var submit: () -> Void = {}

    private static var keyboard: Int { -1 }

    @State private var id: Int?
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.headlessFocus) private var focus
    @Environment(\.textInputTraits) private var traits
    @Environment(\.headlessEditsAtOnce) private var editsAtOnce
    @Environment(\.scrollReveal) private var reveal
    @Environment(\._headlessEditingAsked) private var asked
    @Environment(\.headlessKeyboardItems) private var toolbars
    @Environment(\.isInCoveredLevel) private var isCovered
    private var items: [ToolbarStorage.Item] { toolbars?.all ?? [] }

    func body(content: Content) -> some View {
        content
            .background {
                if isEditing, HeadlessKeyboard.isShown {
                    // One keyboard, whichever field it is for: it stays while they change.
                    PresentedLayerSource(
                        id: Self.keyboard, kind: .keyboard,
                        view: AnyView(HeadlessKeyboardView(traits: traits, text: text.wrappedValue, isMultiline: isMultiline, items: items, isOfLogin: isSecret || traits.keyboardType == .emailAddress)),
                        anchor: CGRect(x: 0, y: 0, width: 0, height: HeadlessKeyboardView.height(traits, items: items))
                    )
                }
            }
            .background {
                // Where the scroll view has to take its content while the keyboard is there.
                if isEditing, HeadlessKeyboard.isShown, let reveal {
                    GeometryReader { geometry in
                        Color.clear
                            .onAppear {
                                reveal.has(geometry.frame(in: .named(ScrollReveal.content)), isNew: true)
                                reveal.show()
                            }
                            .onChange(of: geometry.frame(in: .named(ScrollReveal.content))) { reveal.has($1, isNew: false) }
                            .onDisappear { reveal.field = nil }
                    }
                    .accessibilityHidden(true)
                }
            }
            .onAppear {
                if focus?.wrappedValue == true || editsAtOnce && HeadlessKeyboard.isShown && !_HeadlessTextInput.isEditing { begin() }
            }
            .onChange(of: focus?.wrappedValue) { _, isFocused in
                if isFocused == true { begin() } else if isFocused == false { end() }
            }
            .onTapGesture { if isEnabled { begin() } }
            .accessibilityAction { if isEnabled { begin() } }
            .onAppear {
                guard isEditing else { return }
                // Asked for before it was there, and another field since: that one has it (FocusOnAppear, whose UIKit field
                // brings the keyboard for SwiftUI's: ios-apps run 53045986155).
                if let asked, asked < _HeadlessTextInput.begun { isEditing = false } else { begin() }
            }
            .onChange(of: isEditing) { _, isEditing in
                if isEditing { begin() } else { end() }
            }
            // Its page pushed under another, neither (the oracle's keyboard goes as the page comes: ios-apps run
            // 52427408436, Cronica's search and the film opened from it).
            .onChange(of: isCovered) { _, isCovered in if isCovered { end() } }
            // Gone from the screen, it is not edited any more.
            .onDisappear { end() }
    }

    private func begin() {
        let id = self.id ?? _HeadlessTextInput.makeID()
        self.id = id
        let state = $isEditing, focus = focus
        if !isEditing { state.wrappedValue = true }
        if focus?.wrappedValue == false { focus?.wrappedValue = true }
        _HeadlessTextInput.keyboardHeight = HeadlessKeyboard.isShown ? HeadlessKeyboardView.height(traits, items: items) : 0
        _HeadlessTextInput.begin(.init(
            id: id, text: text, isMultiline: isMultiline, endsOnSubmit: endsOnSubmit, submit: submit,
            ended: {
                state.wrappedValue = false
                focus?.wrappedValue = false
            }
        ))
    }

    private func end() {
        if let id, _HeadlessTextInput.field?.id == id { _HeadlessTextInput.end() }
    }
}

/// The caret: as tall as a line and nothing wide, in the middle of the text's last one.
struct HeadlessCaret: View {
    var body: some View {
        Text(verbatim: "\u{200B}").overlay {
            Capsule().fill(.tint).frame(width: 2, height: 21)
        }
    }
}

private struct HeadlessEditingAskedKey: EnvironmentKey {
    static var defaultValue: Date? { nil }
}

extension EnvironmentValues {
    /// When a field that is edited as it comes on the screen was asked to be: UIKit's, before it is in a window.
    @_spi(Headless)
    public var _headlessEditingAsked: Date? {
        get { self[HeadlessEditingAskedKey.self] }
        set { self[HeadlessEditingAskedKey.self] = newValue }
    }
}

private struct HeadlessEditsAtOnceKey: EnvironmentKey {
    static var defaultValue: Bool { false }
}
#endif

extension EnvironmentValues {
    /// Whether a field here is edited as soon as it is on the screen, if none is.
    var headlessEditsAtOnce: Bool {
        get {
            #if canImport(Darwin)
            false
            #else
            self[HeadlessEditsAtOnceKey.self]
            #endif
        }
        set {
            #if !canImport(Darwin)
            self[HeadlessEditsAtOnceKey.self] = newValue
            #endif
        }
    }
}
