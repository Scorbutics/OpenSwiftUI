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
    var prompt: Text?
    var title: Text?
    var label: Label
    var axis: Axis = .horizontal
    /// What a whole text typed at once does, where that is more than to be the text (a value parsed, a commit).
    var typed: ((String) -> Void)?

    /// A field's height with one line of body text (the oracle: 22⅓).
    static var lineHeight: CGFloat { 22 + 1.0 / 3 }

    /// A field that grows vertically, with one line of body text (the oracle, capture 50331892333:
    /// TextField(_:text:axis:) with Axis.vertical, 21⅓).
    static var verticalLineHeight: CGFloat { 21 + 1.0 / 3 }

    #if !canImport(Darwin)
    @State private var id: Int?
    @State private var isEditing = false
    @Environment(\.submitActions) private var submitActions
    @Environment(\.isEnabled) private var isEnabled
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
    }

    private var plain: some View {
        #if canImport(Darwin)
        field
        #else
        field
            .onTapGesture { if isEnabled { edit() } }
            .accessibilityAction { if isEnabled { edit() } }
            // Gone from the screen, it is not edited any more.
            .onDisappear { if let id, _HeadlessTextInput.field?.id == id { _HeadlessTextInput.end() } }
        #endif
    }

    private var field: some View {
        ZStack(alignment: .leading) {
            if text.wrappedValue.isEmpty {
                if let placeholder = prompt ?? title {
                    placeholder.foregroundStyle(Self.placeholderColor)
                }
            }
            #if canImport(Darwin)
            if !text.wrappedValue.isEmpty { Text(verbatim: text.wrappedValue) }
            #else
            if isEditing {
                HStack(alignment: .lastTextBaseline, spacing: 0) {
                    Text(verbatim: text.wrappedValue)
                    // As tall as a line and nothing wide: the caret is in the middle of the text's last one.
                    Text(verbatim: "\u{200B}").overlay {
                        Capsule().fill(.tint).frame(width: 2, height: 21)
                    }
                }
            } else if !text.wrappedValue.isEmpty {
                Text(verbatim: text.wrappedValue)
            }
            #endif
        }
        // A field that grows vertically wraps its text; the other keeps it on one line.
        .lineLimit(axis == .vertical ? nil : 1)
        .frame(maxWidth: .infinity, minHeight: axis == .vertical ? Self.verticalLineHeight : Self.lineHeight, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        // As the oracle reads one: its text; empty, its prompt, else its title.
        .accessibilityLabel(text.wrappedValue.isEmpty ? prompt ?? title ?? Text(verbatim: "") : Text(verbatim: text.wrappedValue))
        .headlessTextInput(submits: axis == .vertical ? nil : .text) { [text, typed] in
            if let typed { typed($0) } else { text.wrappedValue = $0 }
        }
    }

    #if !canImport(Darwin)
    private func edit() {
        let id = self.id ?? _HeadlessTextInput.makeID()
        self.id = id
        isEditing = true
        let state = $isEditing
        let actions = submitActions
        _HeadlessTextInput.begin(.init(
            id: id, text: text, isMultiline: axis == .vertical,
            submit: { actions.submit(.text) },
            ended: { state.wrappedValue = false }
        ))
    }
    #endif

    /// The colour of a prompt (the documented placeholder text colour: #3C3C43 at 30%).
    static var placeholderColor: Color {
        Color(.sRGB, red: 60.0 / 255, green: 60.0 / 255, blue: 67.0 / 255, opacity: 0.3)
    }
}

@available(*, unavailable)
extension TextField: Sendable {}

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
    }

    @available(*, deprecated)
    @_disfavoredOverload
    nonisolated public init<S>(_ title: S, text: Binding<String>, onEditingChanged: @escaping (Bool) -> Void = { _ in }, onCommit: @escaping () -> Void) where S: StringProtocol {
        self.init(title, text: text)
        typed = { onEditingChanged(true); text.wrappedValue = $0; onEditingChanged(false); onCommit() }
    }

    nonisolated public init(_ titleKey: LocalizedStringKey, text: Binding<String>, onEditingChanged: @escaping (Bool) -> Void) {
        self.init(titleKey, text: text)
        typed = { onEditingChanged(true); text.wrappedValue = $0; onEditingChanged(false) }
    }

    @_disfavoredOverload
    nonisolated public init<S>(_ title: S, text: Binding<String>, onEditingChanged: @escaping (Bool) -> Void) where S: StringProtocol {
        self.init(title, text: text)
        typed = { onEditingChanged(true); text.wrappedValue = $0; onEditingChanged(false) }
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
    fileprivate var textFieldStyle: ((TextField<_TextFieldStyleLabel>) -> AnyView)? {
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
public struct RoundedBorderTextFieldStyle: SystemTextFieldStyle, Sendable {
    public init() {}

    public func _body(configuration: TextField<Self._Label>) -> some View { configuration }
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
