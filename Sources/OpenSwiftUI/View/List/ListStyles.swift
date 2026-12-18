//
//  ListStyles.swift
//  OpenSwiftUI
//
//  Written from the public interface and documentation of SwiftUI (MIT).
//  Status: the styles are declared and recorded in the environment; List draws every one of them
//  as the inset grouped style (iOS's default) for now.
//

@_spi(ForOpenSwiftUIOnly)
public import OpenSwiftUICore

// MARK: - ListStyle

/// A protocol that describes the behavior and appearance of a list.
@available(OpenSwiftUI_v1_0, *)
@MainActor
@preconcurrency
public protocol ListStyle {
    /// Which of the system's looks the style is.
    var _kind: _ListStyleKind { get }
}

/// The system's list looks.
@available(OpenSwiftUI_v1_0, *)
public enum _ListStyleKind: Hashable, Sendable {
    case automatic, plain, grouped, insetGrouped, inset, sidebar
}

private struct ListStyleKindKey: EnvironmentKey {
    static var defaultValue: _ListStyleKind { .automatic }
}

extension EnvironmentValues {
    var listStyleKind: _ListStyleKind {
        get { self[ListStyleKindKey.self] }
        set { self[ListStyleKindKey.self] = newValue }
    }
}

@available(OpenSwiftUI_v1_0, *)
extension View {
    /// Sets the style for lists within this view.
    nonisolated public func listStyle<S>(_ style: S) -> some View where S: ListStyle {
        environment(\.listStyleKind, MainActor.assumeIsolated { style._kind })
    }
}

// MARK: - The styles

/// The list style that describes a platform's default behavior and appearance for a list.
@available(OpenSwiftUI_v1_0, *)
public struct DefaultListStyle: ListStyle {
    public init() {}
    public var _kind: _ListStyleKind { .automatic }
}

/// The list style that describes the behavior and appearance of a plain list.
@available(OpenSwiftUI_v1_0, *)
public struct PlainListStyle: ListStyle {
    public init() {}
    public var _kind: _ListStyleKind { .plain }
}

/// The list style that describes the behavior and appearance of a grouped list.
@available(OpenSwiftUI_v1_0, *)
public struct GroupedListStyle: ListStyle {
    public init() {}
    public var _kind: _ListStyleKind { .grouped }
}

/// The list style that describes the behavior and appearance of an inset grouped list.
@available(OpenSwiftUI_v2_0, *)
public struct InsetGroupedListStyle: ListStyle {
    public init() {}
    public var _kind: _ListStyleKind { .insetGrouped }
}

/// The list style that describes the behavior and appearance of an inset list.
@available(OpenSwiftUI_v2_0, *)
public struct InsetListStyle: ListStyle {
    public init() {}
    public var _kind: _ListStyleKind { .inset }
}

/// The list style that describes the behavior and appearance of a sidebar list.
@available(OpenSwiftUI_v2_0, *)
public struct SidebarListStyle: ListStyle {
    public init() {}
    public var _kind: _ListStyleKind { .sidebar }
}

@available(OpenSwiftUI_v1_0, *)
extension ListStyle where Self == DefaultListStyle {
    /// The list style that describes a platform's default behavior and appearance for a list.
    @MainActor @preconcurrency public static var automatic: DefaultListStyle { .init() }
}

@available(OpenSwiftUI_v1_0, *)
extension ListStyle where Self == PlainListStyle {
    /// The list style that describes the behavior and appearance of a plain list.
    @MainActor @preconcurrency public static var plain: PlainListStyle { .init() }
}

@available(OpenSwiftUI_v1_0, *)
extension ListStyle where Self == GroupedListStyle {
    /// The list style that describes the behavior and appearance of a grouped list.
    @MainActor @preconcurrency public static var grouped: GroupedListStyle { .init() }
}

@available(OpenSwiftUI_v2_0, *)
extension ListStyle where Self == InsetGroupedListStyle {
    /// The list style that describes the behavior and appearance of an inset grouped list.
    @MainActor @preconcurrency public static var insetGrouped: InsetGroupedListStyle { .init() }
}

@available(OpenSwiftUI_v2_0, *)
extension ListStyle where Self == InsetListStyle {
    /// The list style that describes the behavior and appearance of an inset list.
    @MainActor @preconcurrency public static var inset: InsetListStyle { .init() }
}

@available(OpenSwiftUI_v2_0, *)
extension ListStyle where Self == SidebarListStyle {
    /// The list style that describes the behavior and appearance of a sidebar list.
    @MainActor @preconcurrency public static var sidebar: SidebarListStyle { .init() }
}
