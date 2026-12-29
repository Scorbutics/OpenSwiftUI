//
//  Text+AccessibilityModifiers.swift
//  OpenSwiftUICore

// MARK: - Text + Accessibility

@available(OpenSwiftUI_v3_0, *)
extension Text {
    /// Sets an accessibility text content type.
    public func accessibilityTextContentType(_ value: AccessibilityTextContentType) -> Text {
        modified(with: .anyTextModifier(AccessibilityTextModifier(.init(contentType: value))))
    }

    /// Sets the accessibility level of this heading.
    public func accessibilityHeading(_ level: AccessibilityHeadingLevel) -> Text {
        modified(with: .anyTextModifier(AccessibilityTextModifier(.init(headingLevel: level))))
    }

    /// Adds a label to the text that describes its contents, read in place of it.
    public func accessibilityLabel(_ label: Text) -> Text {
        modified(with: .anyTextModifier(AccessibilityTextModifier(.init(label: label))))
    }

    /// Adds a label to the text that describes its contents, read in place of it.
    public func accessibilityLabel(_ labelKey: LocalizedStringKey) -> Text {
        accessibilityLabel(Text(labelKey))
    }

    /// Adds a label to the text that describes its contents, read in place of it.
    @_disfavoredOverload
    public func accessibilityLabel<S>(_ label: S) -> Text where S: StringProtocol {
        accessibilityLabel(Text(label))
    }
}
