//
//  HeadlessTextInput.swift
//  OpenSwiftUI
//
//  Status: WIP. What a keyboard does to a field where there is none: the whole text at once, through the
//  field's accessibility element (`_HeadlessRenderer.type(_:into:)`). Not a caret, a selection or a focus.

import Foundation
import OpenSwiftUICore

struct HeadlessTextInputAction: AccessibilityAction {
    typealias Value = String

    func impliedRole(for traits: AccessibilityTraitStorage) -> AccessibilityRole? { nil }
}

extension View {
    @ViewBuilder
    func headlessTextInput(_ edit: ((String) -> Void)?) -> some View {
        #if canImport(Darwin)
        self
        #else
        accessibilityAction(HeadlessTextInputAction()) { edit?($0) }
        #endif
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
