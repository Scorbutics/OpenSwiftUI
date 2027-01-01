//
//  SecureField.swift
//  OpenSwiftUI
//
//  Status: WIP. A secure field at rest, as an iPhone draws it (motu oracle, ApiCases
//  `SecureField.init(_:text:)`, `SecureField.init(_:text:prompt:)`): as wide as it is offered, one
//  line of body text tall (20⅔ points, where a text field is 22⅓), a bullet for each character at its
//  leading edge; empty, its prompt (else its title) in the placeholder colour. One accessibility
//  element, read as its bullets ("•••"). Editing, focus and submission are not implemented.

public import Foundation
public import OpenSwiftUICore

// MARK: - SecureField

@available(OpenSwiftUI_v1_0, *)
public struct SecureField<Label>: View where Label: View {
    var source: Binding<String>
    var prompt: Text?
    var title: Text?
    var label: Label
    /// Takes a new text, as typed.
    var edit: ((String) -> Void)?
    var committed: (() -> Void)?

    #if !canImport(Darwin)
    @Environment(\.isInListRow) private var isInListRow
    @State private var isEditing = false
    /// As a text field's: what the binding says is shown after each edit.
    @State private var edits = 0
    @Environment(\.submitActions) private var submitActions
    @Environment(\.textFieldStyle) private var style
    #endif

    init(text: Binding<String>, prompt: Text?, title: Text?, label: Label) {
        source = text
        self.prompt = prompt
        self.title = title
        self.label = label
    }

    private var text: String {
        #if !canImport(Darwin)
        _ = edits
        #endif
        return source.wrappedValue
    }

    /// What a secure field shows and reads for its text: a bullet a character.
    private var bullets: String {
        String(repeating: "\u{2022}", count: text.count)
    }

    public var body: some View {
        #if canImport(Darwin)
        field
        #else
        Group {
            if let style {
                // As a text field in it (motu's recording of its own questions, run 51536768696: 370 × 34 in the bordered one).
                style(styled).environment(\.textFieldStyle, nil)
            } else {
                plain
            }
        }
        .modifier(HeadlessPasswordField())
        #endif
    }

    #if !canImport(Darwin)
    private var typed: Binding<String> { Binding(get: { source.wrappedValue }, set: { [edit, edits = $edits] in edit?($0); edits.wrappedValue &+= 1 }) }

    private var styled: TextField<_TextFieldStyleLabel> {
        var field = TextField<_TextFieldStyleLabel>(text: typed, prompt: prompt, title: title, label: _TextFieldStyleLabel())
        field.isSecure = true
        field.committed = committed
        return field
    }

    private var plain: some View {
        field
            .overlay(alignment: .leading) {
                if isEditing { HStack(spacing: 0) { Text(verbatim: bullets).hidden(); HeadlessCaret() }.accessibilityHidden(true) }
            }
            .modifier(HeadlessEditing(text: typed, isSecret: true, isEditing: $isEditing) { [submitActions, committed] in
                committed?()
                submitActions.submit(.text)
            })
    }
    #endif

    private var field: some View {
        ZStack(alignment: .leading) {
            if text.isEmpty {
                if let placeholder = prompt ?? title {
                    placeholder.foregroundStyle(TextField<Text>.placeholderColor)
                }
            } else {
                Text(verbatim: bullets)
            }
        }
        .lineLimit(1)
        // 21 high in a list's row, where a text field is 22 (motu's Twenty, ios-apps run 52254263390).
        .frame(maxWidth: .infinity, minHeight: isInListRow ? 21 : nil, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text.isEmpty ? (title ?? prompt ?? Text(verbatim: "")) : Text(verbatim: bullets))
        .headlessTextInput(submits: .text, edit)
    }
}

@available(*, unavailable)
extension SecureField: Sendable {}

@available(OpenSwiftUI_v3_0, *)
extension SecureField where Label == Text {
    /// Creates a secure field with a prompt generated from a `Text`.
    nonisolated public init(_ titleKey: LocalizedStringKey, text: Binding<String>, prompt: Text?) {
        self.init(text: text, prompt: prompt, title: Text(titleKey), label: Text(titleKey))
        edit = { text.wrappedValue = $0 }
    }

    /// Creates a secure field with a prompt generated from a `Text`.
    @_disfavoredOverload
    nonisolated public init<S>(_ title: S, text: Binding<String>, prompt: Text?) where S: StringProtocol {
        self.init(text: text, prompt: prompt, title: Text(title), label: Text(title))
        edit = { text.wrappedValue = $0 }
    }
}

@available(OpenSwiftUI_v3_0, *)
extension SecureField {
    /// Creates a secure field that binds to a string value.
    nonisolated public init(text: Binding<String>, prompt: Text? = nil, @ViewBuilder label: () -> Label) {
        self.init(text: text, prompt: prompt, title: nil, label: label())
        edit = { text.wrappedValue = $0 }
    }
}

@available(OpenSwiftUI_v1_0, *)
extension SecureField where Label == Text {
    /// Creates a secure field with a text label generated from a localized title string.
    nonisolated public init(_ titleKey: LocalizedStringKey, text: Binding<String>) {
        self.init(text: text, prompt: nil, title: Text(titleKey), label: Text(titleKey))
        edit = { text.wrappedValue = $0 }
    }

    /// Creates a secure field with a text label generated from a title string.
    @_disfavoredOverload
    nonisolated public init<S>(_ title: S, text: Binding<String>) where S: StringProtocol {
        self.init(text: text, prompt: nil, title: Text(title), label: Text(title))
        edit = { text.wrappedValue = $0 }
    }

    @available(*, deprecated, message: "Renamed SecureField.init(_:text:). Use View.onSubmit(of:_:) for functionality previously provided by the onCommit parameter.")
    nonisolated public init(_ titleKey: LocalizedStringKey, text: Binding<String>, onCommit: @escaping () -> Void) {
        self.init(titleKey, text: text)
        committed = onCommit
    }

    @available(*, deprecated, message: "Renamed SecureField.init(_:text:). Use View.onSubmit(of:_:) for functionality previously provided by the onCommit parameter.")
    @_disfavoredOverload
    nonisolated public init<S>(_ title: S, text: Binding<String>, onCommit: @escaping () -> Void) where S: StringProtocol {
        self.init(title, text: text)
        committed = onCommit
    }
}
