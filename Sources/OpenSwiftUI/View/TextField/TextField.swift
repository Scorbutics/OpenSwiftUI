//
//  TextField.swift
//  OpenSwiftUI
//
//  Status: WIP. A field at rest, as an iPhone draws it (motu oracle, iPhone 16 Pro, iOS 18.5): as
//  wide as it is offered, 22⅓ points tall, its text on one line at its leading edge, in the middle
//  of its height; empty, its prompt (else its title) in the placeholder colour. One accessibility
//  element, read as its text, else its prompt or title. Without UIKit it is edited through _HeadlessTextInput: tapped, it
//  takes what is typed at its end, a steady caret after it (the caret is not measured against the
//  oracle; it does not move, and nothing is selected). FocusState and the field styles' looks are not
//  implemented, nor a formatted value edited by the
//  keyboard. A host may also type a whole text at once (HeadlessTypedText.swift).

public import Foundation
public import OpenSwiftUICore

// MARK: - TextField

@available(OpenSwiftUI_v1_0, *)
public struct TextField<Label>: View where Label: View {
    /// What the field edits; a constant for a field at rest only (a formatted value).
    var text: Binding<String>
    @Environment(\.multilineTextAlignment)
    private var textAlignment

    @Environment(\.colorScheme)
    private var colorScheme

    var prompt: Text?
    var title: Text?
    var label: Label
    var axis: Axis = .horizontal
    /// What a whole text typed at once does, where that is more than to be the text (a value parsed, a commit).
    var typed: ((String) -> Void)?
    /// Told as the editing begins and ends, and as the text is submitted.
    var editingChanged: ((Bool) -> Void)?
    var committed: (() -> Void)?
    /// Whether it shows a bullet for each character (a secure field in a style).
    var isSecure = false

    /// A field's height with one line of body text (the oracle: 22⅓).
    static var lineHeight: CGFloat { 22 + 1.0 / 3 }

    /// A field that grows vertically, with one line of body text (the oracle, capture 50331892333:
    /// TextField(_:text:axis:) with Axis.vertical, 21⅓).
    static var verticalLineHeight: CGFloat { 21 + 1.0 / 3 }

    @Environment(\.lowerLineLimit) private var linesKept

    /// How tall it is before it grows: its line, and those its line limit keeps for it (motu's ReActAgent, run
    /// 52525879179: 64⅓ of `lineLimit(3...6)`).
    private var least: CGFloat {
        guard axis == .vertical else { return Self.lineHeight }
        return Self.verticalLineHeight + CGFloat(max(1, linesKept ?? 1) - 1) * (21 + 1.0 / 2)
    }

    #if !canImport(Darwin)
    @State private var isEditingItself = false
    /// Whether it is edited, when its owner has a say (a UIKit field's first responder).
    var editing: Binding<Bool>?
    /// The room around its text that is the field's too.
    var insets = EdgeInsets()
    @Environment(\.submitActions) private var submitActions
    /// What is typed of a formatted value, which is the value's once the editing ends.
    @State private var draft: String?
    /// How often it was typed into: it shows what its binding says after that, though nothing else tells of the change (a
    /// text kept in the user defaults, or in an object nobody observes).
    @State private var edits = 0
    #endif

    init(text: String, prompt: Text?, title: Text?, label: Label) {
        self.init(text: .constant(text), prompt: prompt, title: title, label: label)
    }

    init(text: Binding<String>, prompt: Text?, title: Text?, label: Label) {
        self.text = text
        self.prompt = prompt
        self.title = title
        self.label = label
    }

    public var body: some View {
        StyledTextField(field: TextField<_TextFieldStyleLabel>(self), plain: plain)
    }

    /// The same field, as a style is given it.
    init<L>(_ field: TextField<L>) where Label == _TextFieldStyleLabel {
        self.init(text: field.text, prompt: field.prompt, title: field.title, label: _TextFieldStyleLabel())
        axis = field.axis
        typed = field.typed
        editingChanged = field.editingChanged
        committed = field.committed
        isSecure = field.isSecure
        #if !canImport(Darwin)
        editing = field.editing
        insets = field.insets
        #endif
    }

    private var plain: some View {
        #if canImport(Darwin)
        field
        #else
        field
            .modifier(HeadlessEditing(text: edited, isMultiline: axis == .vertical, endsOnSubmit: editing == nil, isSecret: isSecure, isEditing: isEditing) { [submitActions, committed] in
                // What is submitted is the value read, not the one before.
                if let draft { typed?(draft) }
                committed?()
                submitActions.submit(.text)
            })
            .onChange(of: isEditing.wrappedValue) { _, isEditing in
                editingChanged?(isEditing)
                if !isEditing, let draft {
                    typed?(draft)
                    self.draft = nil
                }
            }
        #endif
    }

    /// Where the text and the prompt are in the field (motu's recording of Cards, run 51817837496: both in the middle
    /// under `multilineTextAlignment(.center)`).
    private var alignment: Alignment {
        switch textAlignment {
        case .leading: .leading
        case .center: .center
        case .trailing: .trailing
        }
    }

    #if canImport(Darwin)
    private var field: some View { line }
    #else
    /// The button is 5⅓ from the field's end, whatever room the field keeps around its text (motu's Twelfths, ios-apps run
    /// 53094336233: from 361 to 380⅔ in fields that end at 386, a rounded one's too).
    private var field: some View {
        let clears = axis == .horizontal && !shown.isEmpty && _HeadlessTextField.clears()(isEditing.wrappedValue)
        return line
            .padding(.trailing, clears ? max(0, 28 - insets.trailing) : 0)
            .overlay(alignment: .trailing) {
                if clears { ClearButton { edited.wrappedValue = "" }.padding(.trailing, 5 + 1.0 / 3) }
            }
    }
    #endif

    private var line: some View {
        ZStack(alignment: alignment) {
            if shown.isEmpty {
                if let placeholder = prompt ?? title {
                    placeholder.foregroundStyle(colorScheme == .dark ? Self.darkPlaceholderColor : Self.placeholderColor)
                }
            }
            #if canImport(Darwin)
            if !shown.isEmpty { Text(verbatim: shown) }
            #else
            if isEditing.wrappedValue {
                HStack(alignment: .lastTextBaseline, spacing: 0) {
                    Text(verbatim: shown)
                    HeadlessCaret()
                }
            } else if !shown.isEmpty {
                Text(verbatim: shown)
            }
            #endif
        }
        // A field that grows vertically wraps its text; the other keeps it on one line.
        .transformEnvironment(\.lineLimit) { if axis == .horizontal { $0 = 1 } }
        .transformEnvironment(\.lowerLineLimit) { $0 = nil }
        .frame(maxWidth: .infinity, minHeight: least, alignment: (linesKept ?? 1) > 1 && axis == .vertical ? Alignment(horizontal: alignment.horizontal, vertical: .top) : alignment)
        #if !canImport(Darwin)
        .padding(insets)
        #endif
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        // As the oracle reads one: its text; empty, its prompt, else its title.
        .accessibilityLabel(shown.isEmpty ? prompt ?? title ?? Text(verbatim: "") : Text(verbatim: shown))
        .headlessTextInput(submits: axis == .vertical ? nil : .text, takeTyped)
    }

    private var takeTyped: (String) -> Void {
        #if canImport(Darwin)
        { [text, typed] in if let typed { typed($0) } else { text.wrappedValue = $0 } }
        #else
        { [text, typed, edits = $edits] in
            if let typed { typed($0) } else { text.wrappedValue = $0 }
            edits.wrappedValue &+= 1
        }
        #endif
    }

    #if !canImport(Darwin)
    private var isEditing: Binding<Bool> { editing ?? $isEditingItself }

    /// The text the keyboard changes: the binding's, or a formatted value's until it is parsed.
    private var edited: Binding<String> {
        let text = text, draft = $draft, edits = $edits
        guard typed != nil, editingChanged == nil else {
            return Binding(get: { text.wrappedValue }, set: { text.wrappedValue = $0; edits.wrappedValue &+= 1 })
        }
        return Binding(get: { draft.wrappedValue ?? text.wrappedValue }, set: { draft.wrappedValue = $0 })
    }
    #endif

    private var shown: String {
        #if canImport(Darwin)
        let said = text.wrappedValue
        #else
        _ = edits
        let said = draft ?? text.wrappedValue
        #endif
        return isSecure ? String(repeating: "\u{2022}", count: said.count) : said
    }

    /// The colour of a prompt (the documented placeholder text colour: #3C3C43 at 30%).
    static var placeholderColor: Color {
        Color(.sRGB, red: 60.0 / 255, green: 60.0 / 255, blue: 67.0 / 255, opacity: 0.3)
    }

    /// The same in the dark (#EBEBF5 at 30%).
    static var darkPlaceholderColor: Color {
        Color(.sRGB, red: 235.0 / 255, green: 235.0 / 255, blue: 245.0 / 255, opacity: 0.3)
    }
}

@available(*, unavailable)
extension TextField: Sendable {}

#if !canImport(Darwin)
@_spi(Headless)
extension TextField where Label == Text {
    /// A field whose owner says when it is edited, and is told.
    public init(_text text: Binding<String>, prompt: Text?, axis: Axis = .horizontal, insets: EdgeInsets = EdgeInsets(), isEditing: Binding<Bool>) {
        self.init(text: text, prompt: prompt, title: nil, label: Text(verbatim: ""))
        self.axis = axis
        self.insets = insets
        editing = isEditing
    }
}
#endif

#if !canImport(Darwin)
/// What an app that has UIKit says of every text field (`UITextField.appearance()`), told by its host.
@_spi(Headless)
@MainActor
public enum _HeadlessTextField {
    /// Whether a field that has text shows the button that clears it, when it is edited and when it is not.
    public static var clears: () -> (_ isEditing: Bool) -> Bool = { { _ in false } }
}

/// The button at a field's end which clears it.
private struct ClearButton: View {
    var clear: () -> Void

    var body: some View {
        Button(action: clear) {
            Image(systemName: "xmark.circle.fill").font(.system(size: 19.5)).foregroundStyle(Color.primary.opacity(0.2)).frame(width: 19 + 2.0 / 3, height: 19).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: "Clear text"))
    }
}
#endif

// MARK: - Text bindings

@available(OpenSwiftUI_v1_0, *)
extension TextField where Label == Text {
    /// Creates a text field with a text label generated from a localized title string.
    nonisolated public init(_ titleKey: LocalizedStringKey, text: Binding<String>) {
        self.init(text: text, prompt: nil, title: Text(titleKey), label: Text(titleKey))
    }

    /// Creates a text field with a text label generated from a title string.
    @_disfavoredOverload
    nonisolated public init<S>(_ title: S, text: Binding<String>) where S: StringProtocol {
        self.init(text: text, prompt: nil, title: Text(title), label: Text(title))
    }

    nonisolated public init(_ titleKey: LocalizedStringKey, text: Binding<String>, prompt: Text?) {
        self.init(text: text, prompt: prompt, title: Text(titleKey), label: Text(titleKey))
    }

    @_disfavoredOverload
    nonisolated public init<S>(_ title: S, text: Binding<String>, prompt: Text?) where S: StringProtocol {
        self.init(text: text, prompt: prompt, title: Text(title), label: Text(title))
    }

    nonisolated public init(_ titleKey: LocalizedStringKey, text: Binding<String>, axis: Axis) {
        self.init(titleKey, text: text)
        self.axis = axis
    }

    @_disfavoredOverload
    nonisolated public init<S>(_ title: S, text: Binding<String>, axis: Axis) where S: StringProtocol {
        self.init(title, text: text)
        self.axis = axis
    }

    nonisolated public init(_ titleKey: LocalizedStringKey, text: Binding<String>, prompt: Text?, axis: Axis) {
        self.init(titleKey, text: text, prompt: prompt)
        self.axis = axis
    }

    @_disfavoredOverload
    nonisolated public init<S>(_ title: S, text: Binding<String>, prompt: Text?, axis: Axis) where S: StringProtocol {
        self.init(title, text: text, prompt: prompt)
        self.axis = axis
    }

    @available(*, deprecated, message: "Renamed TextField.init(_:text:onEditingChanged:). Use FocusState<T> and View.focused(_:equals:) for functionality previously provided by the onCommit parameter.")
    nonisolated public init(_ titleKey: LocalizedStringKey, text: Binding<String>, onEditingChanged: @escaping (Bool) -> Void = { _ in }, onCommit: @escaping () -> Void) {
        self.init(titleKey, text: text)
        typed = { onEditingChanged(true); text.wrappedValue = $0; onEditingChanged(false); onCommit() }
        editingChanged = onEditingChanged
        committed = onCommit
    }

    @available(*, deprecated)
    @_disfavoredOverload
    nonisolated public init<S>(_ title: S, text: Binding<String>, onEditingChanged: @escaping (Bool) -> Void = { _ in }, onCommit: @escaping () -> Void) where S: StringProtocol {
        self.init(title, text: text)
        typed = { onEditingChanged(true); text.wrappedValue = $0; onEditingChanged(false); onCommit() }
        editingChanged = onEditingChanged
        committed = onCommit
    }

    nonisolated public init(_ titleKey: LocalizedStringKey, text: Binding<String>, onEditingChanged: @escaping (Bool) -> Void) {
        self.init(titleKey, text: text)
        typed = { onEditingChanged(true); text.wrappedValue = $0; onEditingChanged(false) }
        editingChanged = onEditingChanged
    }

    @_disfavoredOverload
    nonisolated public init<S>(_ title: S, text: Binding<String>, onEditingChanged: @escaping (Bool) -> Void) where S: StringProtocol {
        self.init(title, text: text)
        typed = { onEditingChanged(true); text.wrappedValue = $0; onEditingChanged(false) }
        editingChanged = onEditingChanged
    }
}

// MARK: - Label views

@available(OpenSwiftUI_v1_0, *)
extension TextField {
    /// Creates a text field with a prompt and a label view (which an iPhone does not show outside a
    /// form).
    nonisolated public init(text: Binding<String>, prompt: Text? = nil, @ViewBuilder label: () -> Label) {
        self.init(text: text, prompt: prompt, title: nil, label: label())
    }

    nonisolated public init(text: Binding<String>, prompt: Text? = nil, axis: Axis, @ViewBuilder label: () -> Label) {
        self.init(text: text, prompt: prompt, label: label)
        self.axis = axis
    }
}

// MARK: - Selection

@available(OpenSwiftUI_v6_0, *)
extension TextField {
    /// Creates a text field whose selection is bound.
    nonisolated public init(_ titleKey: LocalizedStringKey, text: Binding<String>, selection: Binding<TextSelection?>, prompt: Text? = nil, axis: Axis? = nil) where Label == Text {
        self.init(titleKey, text: text, prompt: prompt, axis: axis ?? .horizontal)
    }

    @_disfavoredOverload
    nonisolated public init<S>(_ title: S, text: Binding<String>, selection: Binding<TextSelection?>, prompt: Text? = nil, axis: Axis? = nil) where Label == Text, S: StringProtocol {
        self.init(title, text: text, prompt: prompt, axis: axis ?? .horizontal)
    }

    nonisolated public init(text: Binding<String>, selection: Binding<TextSelection?>, prompt: Text? = nil, axis: Axis? = nil, @ViewBuilder label: () -> Label) {
        self.init(text: text, prompt: prompt, axis: axis ?? .horizontal, label: label)
    }
}

// MARK: - Formatted values

@available(OpenSwiftUI_v3_0, *)
extension TextField {
    /// Creates a text field that binds to a value with a format style.
    nonisolated public init<F>(
        value: Binding<F.FormatInput>,
        format: F,
        prompt: Text? = nil,
        @ViewBuilder label: () -> Label
    ) where F: ParseableFormatStyle, F.FormatOutput == String {
        self.init(text: format.format(value.wrappedValue), prompt: prompt, title: nil, label: label())
        typed = { if let typed = try? format.parseStrategy.parse($0) { value.wrappedValue = typed } }
    }

    nonisolated public init<F>(
        value: Binding<F.FormatInput?>,
        format: F,
        prompt: Text? = nil,
        @ViewBuilder label: () -> Label
    ) where F: ParseableFormatStyle, F.FormatOutput == String {
        self.init(text: value.wrappedValue.map(format.format) ?? "", prompt: prompt, title: nil, label: label())
        typed = { value.wrappedValue = $0.isEmpty ? nil : (try? format.parseStrategy.parse($0)) ?? value.wrappedValue }
    }
}

@available(OpenSwiftUI_v3_0, *)
extension TextField where Label == Text {
    nonisolated public init<F>(_ titleKey: LocalizedStringKey, value: Binding<F.FormatInput>, format: F, prompt: Text? = nil) where F: ParseableFormatStyle, F.FormatOutput == String {
        self.init(text: format.format(value.wrappedValue), prompt: prompt, title: Text(titleKey), label: Text(titleKey))
        typed = { if let typed = try? format.parseStrategy.parse($0) { value.wrappedValue = typed } }
    }

    nonisolated public init<F>(_ titleKey: LocalizedStringKey, value: Binding<F.FormatInput?>, format: F, prompt: Text? = nil) where F: ParseableFormatStyle, F.FormatOutput == String {
        self.init(text: value.wrappedValue.map(format.format) ?? "", prompt: prompt, title: Text(titleKey), label: Text(titleKey))
        typed = { value.wrappedValue = $0.isEmpty ? nil : (try? format.parseStrategy.parse($0)) ?? value.wrappedValue }
    }

    @_disfavoredOverload
    nonisolated public init<S, F>(_ title: S, value: Binding<F.FormatInput>, format: F, prompt: Text? = nil) where S: StringProtocol, F: ParseableFormatStyle, F.FormatOutput == String {
        self.init(text: format.format(value.wrappedValue), prompt: prompt, title: Text(title), label: Text(title))
        typed = { if let typed = try? format.parseStrategy.parse($0) { value.wrappedValue = typed } }
    }

    @_disfavoredOverload
    nonisolated public init<S, F>(_ title: S, value: Binding<F.FormatInput?>, format: F, prompt: Text? = nil) where S: StringProtocol, F: ParseableFormatStyle, F.FormatOutput == String {
        self.init(text: value.wrappedValue.map(format.format) ?? "", prompt: prompt, title: Text(title), label: Text(title))
        typed = { value.wrappedValue = $0.isEmpty ? nil : (try? format.parseStrategy.parse($0)) ?? value.wrappedValue }
    }
}

@available(OpenSwiftUI_v1_0, *)
extension TextField where Label == Text {
    /// Creates a text field that applies a formatter to a bound value.
    nonisolated public init<V>(_ titleKey: LocalizedStringKey, value: Binding<V>, formatter: Formatter) {
        self.init(text: formatter.string(for: value.wrappedValue) ?? "", prompt: nil, title: Text(titleKey), label: Text(titleKey))
        typed = { if let typed = formatter.typedValue(of: $0, as: V.self) { value.wrappedValue = typed } }
    }

    @_disfavoredOverload
    nonisolated public init<S, V>(_ title: S, value: Binding<V>, formatter: Formatter) where S: StringProtocol {
        self.init(text: formatter.string(for: value.wrappedValue) ?? "", prompt: nil, title: Text(title), label: Text(title))
        typed = { if let typed = formatter.typedValue(of: $0, as: V.self) { value.wrappedValue = typed } }
    }

    nonisolated public init<V>(_ titleKey: LocalizedStringKey, value: Binding<V>, formatter: Formatter, prompt: Text?) {
        self.init(text: formatter.string(for: value.wrappedValue) ?? "", prompt: prompt, title: Text(titleKey), label: Text(titleKey))
        typed = { if let typed = formatter.typedValue(of: $0, as: V.self) { value.wrappedValue = typed } }
    }

    @_disfavoredOverload
    nonisolated public init<S, V>(_ title: S, value: Binding<V>, formatter: Formatter, prompt: Text?) where S: StringProtocol {
        self.init(text: formatter.string(for: value.wrappedValue) ?? "", prompt: prompt, title: Text(title), label: Text(title))
        typed = { if let typed = formatter.typedValue(of: $0, as: V.self) { value.wrappedValue = typed } }
    }
}

@available(OpenSwiftUI_v1_0, *)
extension TextField {
    nonisolated public init<V>(value: Binding<V>, formatter: Formatter, prompt: Text? = nil, @ViewBuilder label: () -> Label) {
        self.init(text: formatter.string(for: value.wrappedValue) ?? "", prompt: prompt, title: nil, label: label())
        typed = { if let typed = formatter.typedValue(of: $0, as: V.self) { value.wrappedValue = typed } }
    }
}

// MARK: - TextFieldStyle

/// A specification for the appearance and interaction of a text field. An app's own style draws around the
/// field. WIP: every style of SwiftUI's draws as the default one.
@available(OpenSwiftUI_v1_0, *)
public protocol TextFieldStyle {
    associatedtype _Body: View

    @ViewBuilder
    func _body(configuration: TextField<Self._Label>) -> _Body

    typealias _Label = _TextFieldStyleLabel
}

@available(OpenSwiftUI_v1_0, *)
public struct _TextFieldStyleLabel: View {
    public var body: some View { EmptyView() }
}

private protocol SystemTextFieldStyle: TextFieldStyle {}

private struct TextFieldStyleKey: EnvironmentKey {
    static var defaultValue: ((TextField<_TextFieldStyleLabel>) -> AnyView)? { nil }
}

extension EnvironmentValues {
    /// What an app's own style makes of a field.
    var textFieldStyle: ((TextField<_TextFieldStyleLabel>) -> AnyView)? {
        get { self[TextFieldStyleKey.self] }
        set { self[TextFieldStyleKey.self] = newValue }
    }
}

/// A field as the style in its environment draws it. The field the style is given draws itself.
private struct StyledTextField<Plain: View>: View {
    var field: TextField<_TextFieldStyleLabel>
    var plain: Plain

    @Environment(\.textFieldStyle)
    private var style

    var body: some View {
        if let style {
            style(field).environment(\.textFieldStyle, nil)
        } else {
            plain
        }
    }
}

/// The default text field style, based on the text field's context.
@available(OpenSwiftUI_v1_0, *)
public struct DefaultTextFieldStyle: SystemTextFieldStyle, Sendable {
    public init() {}

    public func _body(configuration: TextField<Self._Label>) -> some View { configuration }
}

/// A text field style with no decoration.
@available(OpenSwiftUI_v1_0, *)
public struct PlainTextFieldStyle: SystemTextFieldStyle, Sendable {
    public init() {}

    public func _body(configuration: TextField<Self._Label>) -> some View { configuration }
}

/// A text field style with a system-defined rounded border.
@available(OpenSwiftUI_v1_0, *)
public struct RoundedBorderTextFieldStyle: TextFieldStyle, Sendable {
    public init() {}

    /// 34 points tall, white in a line of a pixel of black at 20 %, its corners rounded to 5, its text 7 in: all of it
    /// is the field (motu's recording of its own questions, run 51532585461: a field at 16, 763.33, 370 × 34).
    public func _body(configuration: TextField<Self._Label>) -> some View {
        RoundedBorderField(field: configuration)
    }
}

private struct RoundedBorderField: View {
    var field: TextField<_TextFieldStyleLabel>
    @Environment(\.pixelLength) private var pixel

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
        inset
            .frame(minHeight: field.axis == .vertical ? 30 : 34)
            // The page's own ground, black in a dark sheet too (motu's Night, run 52224904988).
            .background { shape.fill(.background).environment(\.backgroundInfo.layer, 0) }
            .overlay(shape.strokeBorder(Color.primary.opacity(0.2), lineWidth: pixel).allowsHitTesting(false))
    }

    private var inset: some View {
        #if canImport(Darwin)
        field.padding(.horizontal, 7)
        #else
        var field = field
        // One that grows is the text alone, 6 in and 4 under the line (motu's SignatureStudio, run 52545438402: 358 by 22
        // in 370 by 30).
        let vertical = field.axis == .vertical ? 0 : (34 - TextField<Label>.lineHeight) / 2
        let side: CGFloat = field.axis == .vertical ? 0 : 7
        field.insets = EdgeInsets(top: vertical, leading: side, bottom: vertical, trailing: side)
        return field.padding(field.axis == .vertical ? EdgeInsets(top: 4 + 1.0 / 3, leading: 6, bottom: 4 + 1.0 / 3, trailing: 6) : EdgeInsets())
        #endif
    }

    private typealias Label = _TextFieldStyleLabel
}

extension TextFieldStyle where Self == DefaultTextFieldStyle {
    public static var automatic: DefaultTextFieldStyle { .init() }
}

extension TextFieldStyle where Self == PlainTextFieldStyle {
    public static var plain: PlainTextFieldStyle { .init() }
}

extension TextFieldStyle where Self == RoundedBorderTextFieldStyle {
    public static var roundedBorder: RoundedBorderTextFieldStyle { .init() }
}

@available(OpenSwiftUI_v1_0, *)
extension View {
    /// Sets the style for text fields within this view.
    nonisolated public func textFieldStyle<S>(_ style: S) -> some View where S: TextFieldStyle {
        environment(\.textFieldStyle, style is any SystemTextFieldStyle ? nil : { AnyView(style._body(configuration: $0)) })
    }
}
