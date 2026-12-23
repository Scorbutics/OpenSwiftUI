//
//  HeadlessTextInput.swift
//  OpenSwiftUI
//
//  Status: WIP. What an iPhone's keyboard does to the field being edited, for a host with no UIKit: a
//  field tapped takes the text the host sends, at its end (the caret is not moved, nothing is selected),
//  until another field is tapped, a one-line field is submitted, or the app ends the editing.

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
