//
//  Badge.swift
//  OpenSwiftUI
//
//  Written from the public interface and documentation of SwiftUI (MIT).
//  Status: a badge at a list row's end and on a tab's item, as motu's Presses on iOS shows them.

public import OpenSwiftUICore

@available(OpenSwiftUI_v3_0, *)
@available(tvOS, unavailable)
@available(watchOS, unavailable)
extension View {
    /// Generates a badge for the view from an integer value: none for zero.
    nonisolated public func badge(_ count: Int) -> some View {
        badge(count == 0 ? nil : Text(count, format: .number))
    }

    /// Generates a badge for the view from a text view: none for nil.
    nonisolated public func badge(_ label: Text?) -> some View {
        containerValue(\.tabItemBadge, label).modifier(RowBadge(label: label))
    }

    /// Generates a badge for the view from a localized string key.
    nonisolated public func badge(_ key: LocalizedStringKey?) -> some View {
        badge(key.map { Text($0) })
    }

    /// Generates a badge for the view from a string.
    @_disfavoredOverload
    nonisolated public func badge<S>(_ label: S?) -> some View where S: StringProtocol {
        badge(label.map { Text($0) })
    }
}

/// Tells the row, or the link that fills it, what its end says.
private struct RowBadge: ViewModifier {
    var label: Text?

    @Environment(\.isInListRow) private var isInListRow

    func body(content: Content) -> some View {
        content
            .environment(\.linkBadge, isInListRow ? label : nil)
            .transformPreference(ListRowLinkKey.self) { [isInListRow, label] in if isInListRow { $0.badge = label } }
    }
}

private struct LinkBadgeKey: EnvironmentKey {
    static var defaultValue: Text? { nil }
}

private struct TabItemBadgeKey: ContainerValueKey {
    static var defaultValue: Text? { nil }
}

extension EnvironmentValues {
    /// What a link in a list's row says before its disclosure indicator.
    var linkBadge: Text? {
        get { self[LinkBadgeKey.self] }
        set { self[LinkBadgeKey.self] = newValue }
    }
}

extension ContainerValues {
    /// What the item of the tab a view is the content of has at its corner.
    var tabItemBadge: Text? {
        get { self[TabItemBadgeKey.self] }
        set { self[TabItemBadgeKey.self] = newValue }
    }
}
