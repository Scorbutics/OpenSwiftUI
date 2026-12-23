//
//  HeadlessTextInput.swift
//  OpenSwiftUI
//
//  Status: WIP. What an iPhone's keyboard does to the field being edited, for a host with no UIKit: a
//  field tapped takes the text the host sends, at its end (the caret is not moved, nothing is selected),
//  until another field is tapped, a one-line field is submitted, or the app ends the editing.

import Foundation
public import OpenSwiftUICore

/// The keyboard, as the host has it.
@_spi(Headless)
@MainActor
public enum _HeadlessTextInput {
    /// The field being edited.
    struct Field {
        let id: Int
        var text: Binding<String>
        var isMultiline: Bool
        var submit: () -> Void
        var ended: () -> Void
    }

    static var field: Field?
    private static var nextID = 0
    /// What an input method is still composing: the end of the field's text, replaced by what comes next.
    private static var composing = ""

    /// Told when a field begins to be edited (the keyboard comes up), and when none is any more.
    public static var onChange: (_ isEditing: Bool) -> Void = { _ in }

    /// Whether the app wants a keyboard: a field is being edited.
    public static var isEditing: Bool { field != nil }

    static func makeID() -> Int { nextID += 1; return nextID }

    static func begin(_ next: Field) {
        guard field?.id != next.id else { return }
        let wasEditing = isEditing
        composing = ""
        let last = field
        field = next
        last?.ended()
        if !wasEditing { onChange(true) }
    }

    /// Ends the editing, as the field resigning first responder does.
    public static func end() {
        guard let last = field else { return }
        composing = ""
        field = nil
        last.ended()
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
        end()
        field.submit()
        return true
    }

    /// Forgets the field, with nothing told (a new app).
    public static func reset() {
        field = nil
        composing = ""
    }
}

// MARK: - A whole text at once

// What a tool types into a field without its keyboard: the whole text, through the field's accessibility
// element (`_HeadlessRenderer.type(_:into:)`).

struct HeadlessTextInputAction: AccessibilityAction {
    typealias Value = String

    func impliedRole(for traits: AccessibilityTraitStorage) -> AccessibilityRole? { nil }
}

extension View {
    /// Takes a typed text, then what return does when `submits`: the submit actions around the field.
    @ViewBuilder
    func headlessTextInput(submits triggers: SubmitTriggers? = nil, _ edit: ((String) -> Void)?) -> some View {
        #if canImport(Darwin)
        self
        #else
        modifier(HeadlessTextInput(triggers: triggers, edit: edit))
        #endif
    }
}

#if !canImport(Darwin)
private struct HeadlessTextInput: ViewModifier {
    var triggers: SubmitTriggers?
    var edit: ((String) -> Void)?

    @Environment(\.submitActions)
    private var actions

    func body(content: Content) -> some View {
        content.typed {
            edit?($0)
            if let triggers { actions.submit(triggers) }
        }
    }
}
#endif

extension View {
    fileprivate func typed(_ action: @escaping (String) -> Void) -> some View {
        accessibilityAction(HeadlessTextInputAction(), action)
    }
}

extension [SubmitAction] {
    /// Calls what a submission of this kind triggers, the nearest to the field first.
    func submit(_ triggers: SubmitTriggers) {
        for action in reversed() where !action.triggers.isDisjoint(with: triggers) { action.action() }
    }
}

extension Formatter {
    /// A typed text as the value a field is bound to, when this formatter reads it.
    func typedValue<V>(of text: String, as type: V.Type) -> V? {
        guard let number = (self as? NumberFormatter)?.number(from: text) else {
            return (self as? DateFormatter)?.date(from: text) as? V
        }
        return number as? V ?? number.doubleValue as? V ?? number.intValue as? V ?? number.decimalValue as? V
            ?? number.floatValue as? V ?? CGFloat(number.doubleValue) as? V
    }
}
