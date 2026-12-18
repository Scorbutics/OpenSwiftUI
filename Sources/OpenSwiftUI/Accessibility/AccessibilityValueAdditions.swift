//
//  AccessibilityValueAdditions.swift
//  OpenSwiftUI
//
//  Audited for 6.5.4
//  Status: WIP

public import OpenSwiftUICore

// MARK: - View + AccessibilityValue

extension View {
    func accessibilityValue(
        _ storage: AccessibilityValueStorage
    ) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        accessibility(AccessibilityProperties.ValueKey.self, storage)
    }
}

// MARK: - View + accessibilityValue (public)

@available(OpenSwiftUI_v2_0, *)
extension View {
    /// Adds a textual description of the value that the view contains.
    nonisolated public func accessibilityValue(
        _ valueDescription: Text
    ) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        accessibilityValue(AccessibilityValueStorage(AccessibilityEmptyValue?.none, description: valueDescription))
    }

    /// Adds a textual description of the value that the view contains.
    nonisolated public func accessibilityValue(
        _ valueKey: LocalizedStringKey
    ) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        accessibilityValue(Text(valueKey))
    }

    /// Adds a textual description of the value that the view contains.
    @_disfavoredOverload
    nonisolated public func accessibilityValue<S>(
        _ value: S
    ) -> ModifiedContent<Self, AccessibilityAttachmentModifier> where S: StringProtocol {
        accessibilityValue(Text(value))
    }
}

@available(OpenSwiftUI_v5_0, *)
extension View {
    /// Adds a textual description of the value that the view contains, if enabled.
    nonisolated public func accessibilityValue(
        _ valueDescription: Text,
        isEnabled: Bool
    ) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        accessibility(
            AccessibilityProperties.ValueKey.self,
            AccessibilityValueStorage(AccessibilityEmptyValue?.none, description: valueDescription),
            isEnabled: isEnabled
        )
    }

    /// Adds a textual description of the value that the view contains, if enabled.
    nonisolated public func accessibilityValue(
        _ valueKey: LocalizedStringKey,
        isEnabled: Bool
    ) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        accessibilityValue(Text(valueKey), isEnabled: isEnabled)
    }

    /// Adds a textual description of the value that the view contains, if enabled.
    @_disfavoredOverload
    nonisolated public func accessibilityValue<S>(
        _ value: S,
        isEnabled: Bool
    ) -> ModifiedContent<Self, AccessibilityAttachmentModifier> where S: StringProtocol {
        accessibilityValue(Text(value), isEnabled: isEnabled)
    }
}

@available(OpenSwiftUI_v2_0, *)
extension ModifiedContent where Modifier == AccessibilityAttachmentModifier {
    /// Adds a textual description of the value that the view contains.
    nonisolated public func accessibilityValue(_ valueDescription: Text) -> ModifiedContent<Content, Modifier> {
        accessibilityValue(AccessibilityValueStorage(AccessibilityEmptyValue?.none, description: valueDescription))
    }

    /// Adds a textual description of the value that the view contains.
    nonisolated public func accessibilityValue(_ valueKey: LocalizedStringKey) -> ModifiedContent<Content, Modifier> {
        accessibilityValue(Text(valueKey))
    }

    /// Adds a textual description of the value that the view contains.
    @_disfavoredOverload
    nonisolated public func accessibilityValue<S>(_ value: S) -> ModifiedContent<Content, Modifier> where S: StringProtocol {
        accessibilityValue(Text(value))
    }
}

// MARK: - ModifiedContent + AccessibilityValue

extension ModifiedContent where Modifier == AccessibilityAttachmentModifier {
    func accessibilityValue(
        _ storage: AccessibilityValueStorage
    ) -> ModifiedContent<Content, Modifier> {
        update(AccessibilityProperties.ValueKey.self, combining: storage)
    }

    func accessibilityValue<V>(
        _ value: V,
        description: Text? = nil
    ) -> ModifiedContent<Content, Modifier> where V: AccessibilityValue, V: Codable {
        accessibilityValue(AccessibilityValueStorage(value, description: description))
    }
}

// MARK: - AccessibilitySetValueAction

struct AccessibilitySetValueAction: AccessibilityAction {
    typealias Value = AccessibilityNumber

    func impliedRole(for traits: AccessibilityTraitStorage) -> AccessibilityRole? {
        nil
    }
}

extension ModifiedContent where Modifier == AccessibilityAttachmentModifier {
    func accessibilitySetValueAction(
        _ handler: @escaping (AccessibilityNumber) -> Void
    ) -> ModifiedContent<Content, Modifier> {
        accessibilityAction(AccessibilitySetValueAction(), handler)
    }
}
