//
//  AccessibilityIdentifierAndHints.swift
//  OpenSwiftUI
//
//  Written from the public interface and documentation of SwiftUI (MIT).
//  Status: the identifier, hint and input labels are set on the element's properties; none of them
//  is part of what an element reads or how it is drawn.
//

public import OpenSwiftUICore

// MARK: - Identifier

@available(OpenSwiftUI_v2_0, *)
extension View {
    /// Uses the string you specify to identify the view.
    nonisolated public func accessibilityIdentifier(
        _ identifier: String
    ) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        accessibility(AccessibilityProperties.IdentifierKey.self, AccessibilityIdentifierStorage(identifier))
    }

    /// Uses the string you specify to identify the view, if enabled.
    nonisolated public func accessibilityIdentifier(
        _ identifier: String,
        isEnabled: Bool
    ) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        accessibility(
            AccessibilityProperties.IdentifierKey.self,
            AccessibilityIdentifierStorage(identifier),
            isEnabled: isEnabled
        )
    }
}

// MARK: - Hint

@available(OpenSwiftUI_v2_0, *)
extension View {
    /// Communicates to the user what happens after performing the view's action.
    nonisolated public func accessibilityHint(
        _ hint: Text
    ) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        accessibility(AccessibilityProperties.HintsKey.self, [hint])
    }

    /// Communicates to the user what happens after performing the view's action.
    nonisolated public func accessibilityHint(
        _ hintKey: LocalizedStringKey
    ) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        accessibilityHint(Text(hintKey))
    }

    /// Communicates to the user what happens after performing the view's action.
    @_disfavoredOverload
    nonisolated public func accessibilityHint<S>(
        _ hint: S
    ) -> ModifiedContent<Self, AccessibilityAttachmentModifier> where S: StringProtocol {
        accessibilityHint(Text(hint))
    }

    /// Communicates to the user what happens after performing the view's action, if enabled.
    nonisolated public func accessibilityHint(
        _ hint: Text,
        isEnabled: Bool
    ) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        accessibility(AccessibilityProperties.HintsKey.self, [hint], isEnabled: isEnabled)
    }

    /// Communicates to the user what happens after performing the view's action, if enabled.
    nonisolated public func accessibilityHint(
        _ hintKey: LocalizedStringKey,
        isEnabled: Bool
    ) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        accessibilityHint(Text(hintKey), isEnabled: isEnabled)
    }

    /// Communicates to the user what happens after performing the view's action, if enabled.
    @_disfavoredOverload
    nonisolated public func accessibilityHint<S>(
        _ hint: S,
        isEnabled: Bool
    ) -> ModifiedContent<Self, AccessibilityAttachmentModifier> where S: StringProtocol {
        accessibilityHint(Text(hint), isEnabled: isEnabled)
    }
}

// MARK: - Input labels

@available(OpenSwiftUI_v2_0, *)
extension View {
    /// Sets alternate input labels with which users identify a view.
    nonisolated public func accessibilityInputLabels(
        _ inputLabels: [Text]
    ) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        accessibility(AccessibilityProperties.InputLabelsKey.self, inputLabels)
    }

    /// Sets alternate input labels with which users identify a view.
    nonisolated public func accessibilityInputLabels(
        _ inputLabelKeys: [LocalizedStringKey]
    ) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        accessibilityInputLabels(inputLabelKeys.map { Text($0) })
    }

    /// Sets alternate input labels with which users identify a view.
    @_disfavoredOverload
    nonisolated public func accessibilityInputLabels<S>(
        _ inputLabels: [S]
    ) -> ModifiedContent<Self, AccessibilityAttachmentModifier> where S: StringProtocol {
        accessibilityInputLabels(inputLabels.map { Text($0) })
    }

    /// Sets alternate input labels with which users identify a view, if enabled.
    nonisolated public func accessibilityInputLabels(
        _ inputLabels: [Text],
        isEnabled: Bool
    ) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        accessibility(AccessibilityProperties.InputLabelsKey.self, inputLabels, isEnabled: isEnabled)
    }

    /// Sets alternate input labels with which users identify a view, if enabled.
    nonisolated public func accessibilityInputLabels(
        _ inputLabelKeys: [LocalizedStringKey],
        isEnabled: Bool
    ) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        accessibilityInputLabels(inputLabelKeys.map { Text($0) }, isEnabled: isEnabled)
    }

    /// Sets alternate input labels with which users identify a view, if enabled.
    @_disfavoredOverload
    nonisolated public func accessibilityInputLabels<S>(
        _ inputLabels: [S],
        isEnabled: Bool
    ) -> ModifiedContent<Self, AccessibilityAttachmentModifier> where S: StringProtocol {
        accessibilityInputLabels(inputLabels.map { Text($0) }, isEnabled: isEnabled)
    }
}

// MARK: - Sort priority

@available(OpenSwiftUI_v2_0, *)
extension View {
    /// Sets the sort priority order for this view's accessibility element, relative to other
    /// elements at the same level: a higher priority reads first; equal priorities keep their
    /// order.
    nonisolated public func accessibilitySortPriority(
        _ sortPriority: Double
    ) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        accessibility(AccessibilityProperties.SortPriorityKey.self, sortPriority)
    }
}
