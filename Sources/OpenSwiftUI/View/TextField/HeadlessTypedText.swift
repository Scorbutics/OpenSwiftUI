//
//  HeadlessTypedText.swift
//  OpenSwiftUI
//
//  Status: WIP. What a keyboard does to a field where there is none: the whole text at once, through the
//  field's accessibility element (`_HeadlessRenderer.type(_:into:)`). A keyboard is
//  HeadlessTextInput.swift's.

import Foundation
import OpenSwiftUICore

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
