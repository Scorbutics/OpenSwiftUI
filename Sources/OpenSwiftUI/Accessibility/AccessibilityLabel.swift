//
//  AccessibilityLabel.swift
//  OpenSwiftUI
//
//  Audited for 6.5.4
//  Status: Complete

import OpenSwiftUICore

// MARK: - View + AccessibilityLabel

@available(OpenSwiftUI_v1_0, *)
extension View {
    /// Adds a label to the view that describes its contents.
    ///
    /// Use this method to provide an accessibility label for a view that doesn't display text, like
    /// an icon. For example, you could use this method to label a button that plays music with the
    /// text "Play". Don't include text in the label that repeats information that users already
    /// have. For example, don't use the label "Play button" because a button already has a trait
    /// that identifies it as a button.
    nonisolated public func accessibilityLabel(
        _ label: Text
    ) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        accessibility(AccessibilityProperties.LabelKey.self, AccessibilityLabelStorage(texts: [label]))
    }

    /// Adds a label to the view that describes its contents.
    nonisolated public func accessibilityLabel(
        _ labelKey: LocalizedStringKey
    ) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        accessibilityLabel(Text(labelKey))
    }

    /// Adds a label to the view that describes its contents.
    @_disfavoredOverload
    nonisolated public func accessibilityLabel<S>(
        _ label: S
    ) -> ModifiedContent<Self, AccessibilityAttachmentModifier> where S: StringProtocol {
        accessibilityLabel(Text(label))
    }
}

extension View {
    func accessibilityLabel<Label>(
        _ placement: AccessibilityLabelStorage.Placement,
        @ViewBuilder label: () -> Label
    ) -> some View where Label: View {
        accessibilityAttachment(content: label()) { tree in
            var label = tree.mergedProperties?.labelStorage
            label?.placement = placement
            var attachment = AccessibilityAttachment()
            attachment.properties.labelStorage = label
            tree = .leaf(attachment)
        }
    }
}
