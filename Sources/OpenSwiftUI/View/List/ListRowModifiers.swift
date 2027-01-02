//
//  ListRowModifiers.swift
//  OpenSwiftUI
//
//  Written from the public interface and documentation of SwiftUI (MIT).
//  Status: a row's background, separator visibility and tint are read by List; section separators
//  and item tints are recorded, and change nothing outside a list (the oracle draws such a view
//  as it is).
//

public import Foundation
@_spi(ForOpenSwiftUIOnly)
public import OpenSwiftUICore

// MARK: - Row background

struct ListRowBackgroundTraitKey: _ViewTraitKey {
    static var defaultValue: AnyView? { nil }
}

@available(OpenSwiftUI_v1_0, *)
extension View {
    /// Places a custom background view behind a list row item.
    nonisolated public func listRowBackground<V>(_ view: V?) -> some View where V: View {
        _trait(ListRowBackgroundTraitKey.self, view.map { AnyView($0) })
    }
}

// MARK: - Separators

struct ListSeparatorTrait {
    var visibility: Visibility = .automatic
    var edges: VerticalEdge.Set = .all
    var tint: Color?

    /// Whether the line at an edge is drawn.
    func isShown(_ edge: VerticalEdge.Set) -> Bool { visibility != .hidden || !edges.contains(edge) }
}

struct ListRowSeparatorTraitKey: _ViewTraitKey {
    static var defaultValue: ListSeparatorTrait { .init() }
}

struct ListSectionSeparatorTraitKey: _ViewTraitKey {
    static var defaultValue: ListSeparatorTrait { .init() }
}

@available(OpenSwiftUI_v3_0, *)
extension View {
    /// Sets the display mode for the separator associated with this specific row.
    nonisolated public func listRowSeparator(
        _ visibility: Visibility,
        edges: VerticalEdge.Set = .all
    ) -> some View {
        _trait(ListRowSeparatorTraitKey.self, ListSeparatorTrait(visibility: visibility, edges: edges))
    }

    /// Sets the tint color associated with a row.
    nonisolated public func listRowSeparatorTint(
        _ color: Color?,
        edges: VerticalEdge.Set = .all
    ) -> some View {
        _trait(ListRowSeparatorTraitKey.self, ListSeparatorTrait(edges: edges, tint: color))
    }

    /// Sets whether to hide the separator associated with a list section.
    nonisolated public func listSectionSeparator(
        _ visibility: Visibility,
        edges: VerticalEdge.Set = .all
    ) -> some View {
        _trait(ListSectionSeparatorTraitKey.self, ListSeparatorTrait(visibility: visibility, edges: edges))
    }

    /// Sets the tint color associated with a section.
    nonisolated public func listSectionSeparatorTint(
        _ color: Color?,
        edges: VerticalEdge.Set = .all
    ) -> some View {
        _trait(ListSectionSeparatorTraitKey.self, ListSeparatorTrait(edges: edges, tint: color))
    }
}

// MARK: - ListItemTint

/// A tint effect configuration that you can apply to content in a list.
@available(OpenSwiftUI_v2_0, *)
public struct ListItemTint: Sendable {
    enum Storage {
        case fixed(Color)
        case preferred(Color)
        case monochrome
    }

    let storage: Storage

    /// An explicit tint color.
    public static func fixed(_ tint: Color) -> ListItemTint {
        ListItemTint(storage: .fixed(tint))
    }

    /// A tint color preference that the system can override.
    public static func preferred(_ tint: Color) -> ListItemTint {
        ListItemTint(storage: .preferred(tint))
    }

    /// A standard grayscale tint effect.
    public static let monochrome = ListItemTint(storage: .monochrome)
}

extension ListItemTint.Storage: Sendable {}

private struct ListItemTintKey: EnvironmentKey {
    static var defaultValue: ListItemTint? { nil }
}

extension EnvironmentValues {
    var listItemTint: ListItemTint? {
        get { self[ListItemTintKey.self] }
        set { self[ListItemTintKey.self] = newValue }
    }
}

@available(OpenSwiftUI_v2_0, *)
extension View {
    /// Sets a fixed tint color for content in a list.
    nonisolated public func listItemTint(_ tint: Color?) -> some View {
        environment(\.listItemTint, tint.map { .fixed($0) })
    }

    /// Sets the tint effect for content in a list.
    nonisolated public func listItemTint(_ tint: ListItemTint?) -> some View {
        environment(\.listItemTint, tint)
    }
}

// MARK: - Row and header heights

private struct DefaultMinListRowHeightKey: EnvironmentKey {
    #if canImport(Darwin)
    static var defaultValue: CGFloat { 44 }
    #else
    static var defaultValue: CGFloat { ListMetrics.minRowHeight }
    #endif
}

private struct DefaultMinListHeaderHeightKey: EnvironmentKey {
    static var defaultValue: CGFloat? { nil }
}

@available(OpenSwiftUI_v1_0, *)
extension EnvironmentValues {
    /// The default minimum height of a row in a list.
    public var defaultMinListRowHeight: CGFloat {
        get { self[DefaultMinListRowHeightKey.self] }
        set { self[DefaultMinListRowHeightKey.self] = newValue }
    }

    /// The default minimum height of a header in a list.
    public var defaultMinListHeaderHeight: CGFloat? {
        get { self[DefaultMinListHeaderHeightKey.self] }
        set { self[DefaultMinListHeaderHeightKey.self] = newValue }
    }
}
