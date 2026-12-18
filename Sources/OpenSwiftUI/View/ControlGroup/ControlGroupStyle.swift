//
//  ControlGroupStyle.swift
//  OpenSwiftUI
//
//  Written from the public interface (MIT).

public import OpenSwiftUICore

// MARK: - ControlGroupStyle

/// Defines the implementation of all control groups within a view
/// hierarchy.
@available(OpenSwiftUI_v3_0, *)
@available(watchOS, unavailable)
@MainActor
@preconcurrency
public protocol ControlGroupStyle {
    associatedtype Body: View

    @ViewBuilder
    func makeBody(configuration: Configuration) -> Body

    typealias Configuration = ControlGroupStyleConfiguration
}

/// The properties of a control group.
@available(OpenSwiftUI_v3_0, *)
@available(watchOS, unavailable)
public struct ControlGroupStyleConfiguration {
    /// A type-erased content of a `ControlGroup`.
    @MainActor
    @preconcurrency
    public struct Content: View {
        var view: AnyView
        public var body: some View { view }
    }

    /// A view that describes the content of a `ControlGroup`.
    public let content: ControlGroupStyleConfiguration.Content

    /// A type-erased label of a `ControlGroup`.
    @available(OpenSwiftUI_v4_0, *)
    @MainActor
    @preconcurrency
    public struct Label: View {
        var view: AnyView
        public var body: some View { view }
    }

    /// A view that provides the optional label of the `ControlGroup`.
    @available(OpenSwiftUI_v4_0, *)
    public let label: ControlGroupStyleConfiguration.Label
}

@available(*, unavailable)
extension ControlGroupStyleConfiguration: Sendable {}

// MARK: - Built-in styles

/// The default control group style. Inline, every built-in style lays the
/// group out as one platter of segments.
@available(OpenSwiftUI_v3_0, *)
@available(watchOS, unavailable)
public struct AutomaticControlGroupStyle: ControlGroupStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        ControlGroupSegmentsView(content: configuration.content)
    }
}

/// A control group style that presents its content as a palette.
@available(OpenSwiftUI_v5_0, *)
@available(watchOS, unavailable)
public struct PaletteControlGroupStyle: ControlGroupStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        ControlGroupSegmentsView(content: configuration.content)
    }
}

/// The navigation control group style.
@available(OpenSwiftUI_v3_0, *)
@available(watchOS, unavailable)
public struct NavigationControlGroupStyle: ControlGroupStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        ControlGroupSegmentsView(content: configuration.content)
    }
}

/// A control group style that presents its content as a menu when the user
/// presses the control, or as a submenu when nested within a larger menu.
@available(OpenSwiftUI_v4_0, *)
@available(watchOS, unavailable)
public struct MenuControlGroupStyle: ControlGroupStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        ControlGroupSegmentsView(content: configuration.content)
    }
}

/// A control group style that presents its content as a compact menu.
@available(OpenSwiftUI_v4_0, *)
@available(watchOS, unavailable)
public struct CompactMenuControlGroupStyle: ControlGroupStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        ControlGroupSegmentsView(content: configuration.content)
    }
}

@available(OpenSwiftUI_v3_0, *)
@available(watchOS, unavailable)
extension ControlGroupStyle where Self == AutomaticControlGroupStyle {
    public static var automatic: AutomaticControlGroupStyle { .init() }
}

@available(OpenSwiftUI_v5_0, *)
@available(watchOS, unavailable)
extension ControlGroupStyle where Self == PaletteControlGroupStyle {
    public static var palette: PaletteControlGroupStyle { .init() }
}

@available(OpenSwiftUI_v3_0, *)
@available(watchOS, unavailable)
extension ControlGroupStyle where Self == NavigationControlGroupStyle {
    public static var navigation: NavigationControlGroupStyle { .init() }
}

@available(OpenSwiftUI_v4_0, *)
@available(watchOS, unavailable)
extension ControlGroupStyle where Self == MenuControlGroupStyle {
    public static var menu: MenuControlGroupStyle { .init() }
}

@available(OpenSwiftUI_v4_0, *)
@available(watchOS, unavailable)
extension ControlGroupStyle where Self == CompactMenuControlGroupStyle {
    public static var compactMenu: CompactMenuControlGroupStyle { .init() }
}

// MARK: - View + controlGroupStyle

/// A style, type-erased for the environment.
struct AnyControlGroupStyle {
    let makeBody: @MainActor (ControlGroupStyleConfiguration) -> AnyView

    init<S: ControlGroupStyle>(_ style: S) {
        makeBody = { AnyView(style.makeBody(configuration: $0)) }
    }
}

private struct ControlGroupStyleKey: EnvironmentKey {
    static var defaultValue: AnyControlGroupStyle? { nil }
}

extension EnvironmentValues {
    var controlGroupStyle: AnyControlGroupStyle? {
        get { self[ControlGroupStyleKey.self] }
        set { self[ControlGroupStyleKey.self] = newValue }
    }
}

@available(OpenSwiftUI_v3_0, *)
@available(watchOS, unavailable)
extension View {
    /// Sets the style for control groups within this view.
    nonisolated public func controlGroupStyle<S>(_ style: S) -> some View where S: ControlGroupStyle {
        environment(\.controlGroupStyle, AnyControlGroupStyle(style))
    }
}
