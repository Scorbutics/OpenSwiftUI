//
//  TabViewStyle.swift
//  OpenSwiftUI
//
//  Written from the public interface and documentation of SwiftUI (MIT).
//  Status: WIP. A tab view's style is set in its environment; the page style shows its pages with no
//  tab bar (its index dots are not drawn yet). The sidebar-adaptable and tab-bar-only styles draw a
//  tab bar, as the automatic style does on iPhone.
//

public import OpenSwiftUICore

// MARK: - TabViewStyle

/// A specification for the appearance and interaction of a tab view.
@available(OpenSwiftUI_v2_0, *)
@MainActor
@preconcurrency
public protocol TabViewStyle {
    /// Whether the style shows its tabs as pages, with no tab bar.
    nonisolated static var _isPaged: Bool { get }
}

@available(OpenSwiftUI_v2_0, *)
extension TabViewStyle {
    nonisolated public static var _isPaged: Bool { false }
}

/// The default tab view style.
@available(OpenSwiftUI_v2_0, *)
public struct DefaultTabViewStyle: TabViewStyle {
    public init() {}
}

/// A tab view style that shows a tab bar.
@available(OpenSwiftUI_v6_0, *)
public struct TabBarOnlyTabViewStyle: TabViewStyle {
    public init() {}
}

/// A tab view style that displays a tab bar when possible, and a sidebar otherwise.
@available(OpenSwiftUI_v6_0, *)
public struct SidebarAdaptableTabViewStyle: TabViewStyle {
    public init() {}
}

/// A tab view style that implements a paged scrolling tab view.
@available(OpenSwiftUI_v2_0, *)
public struct PageTabViewStyle: TabViewStyle {
    /// A style for displaying the page index view.
    public struct IndexDisplayMode: Sendable {
        enum Role {
            case automatic
            case always
            case never
        }

        var role: Role

        /// Displays an index view when there are more than one page.
        public static let automatic = IndexDisplayMode(role: .automatic)

        /// Always display an index view regardless of page count.
        public static let always = IndexDisplayMode(role: .always)

        /// Never display an index view.
        public static let never = IndexDisplayMode(role: .never)
    }

    var indexDisplayMode: IndexDisplayMode

    /// Creates a new paged tab view style.
    public init(indexDisplayMode: IndexDisplayMode = .automatic) {
        self.indexDisplayMode = indexDisplayMode
    }

    nonisolated public static var _isPaged: Bool { true }
}

@available(OpenSwiftUI_v2_0, *)
extension TabViewStyle where Self == DefaultTabViewStyle {
    /// The default tab view style.
    public static var automatic: DefaultTabViewStyle { .init() }
}

@available(OpenSwiftUI_v6_0, *)
extension TabViewStyle where Self == TabBarOnlyTabViewStyle {
    /// A tab view style that shows a tab bar.
    public static var tabBarOnly: TabBarOnlyTabViewStyle { .init() }
}

@available(OpenSwiftUI_v6_0, *)
extension TabViewStyle where Self == SidebarAdaptableTabViewStyle {
    /// A tab view style that displays a tab bar when possible, and a sidebar otherwise.
    public static var sidebarAdaptable: SidebarAdaptableTabViewStyle { .init() }
}

@available(OpenSwiftUI_v2_0, *)
extension TabViewStyle where Self == PageTabViewStyle {
    /// A tab view style that implements a paged scrolling tab view.
    public static var page: PageTabViewStyle { .init() }

    /// A tab view style that implements a paged scrolling tab view with an index display mode.
    public static func page(indexDisplayMode: PageTabViewStyle.IndexDisplayMode) -> PageTabViewStyle {
        .init(indexDisplayMode: indexDisplayMode)
    }
}

// MARK: - AdaptableTabBarPlacement

/// Where an adaptable tab view has its tabs first: in a bar, or beside its content.
@available(OpenSwiftUI_v6_0, *)
public struct AdaptableTabBarPlacement: Hashable, Sendable {
    enum Role: Hashable { case automatic, tabBar, sidebar }
    var role: Role

    /// Where the system has them.
    public static let automatic = AdaptableTabBarPlacement(role: .automatic)
    /// In a tab bar.
    public static let tabBar = AdaptableTabBarPlacement(role: .tabBar)
    /// In a sidebar.
    public static let sidebar = AdaptableTabBarPlacement(role: .sidebar)
}

@available(OpenSwiftUI_v6_0, *)
extension View {
    /// The tabs' first place where a tab view can have them in a sidebar. A phone, and the bar shown here, have the bar only.
    nonisolated public func defaultAdaptableTabBarPlacement(_ defaultPlacement: AdaptableTabBarPlacement = .automatic) -> some View {
        self
    }
}

// MARK: - View + tabViewStyle

private struct TabViewIsPagedKey: EnvironmentKey {
    static var defaultValue: Bool { false }
}

private struct PageIndexDisplayModeKey: EnvironmentKey {
    static var defaultValue: PageTabViewStyle.IndexDisplayMode { .automatic }
}

extension EnvironmentValues {
    /// When a paged tab view shows its index.
    var pageIndexDisplayMode: PageTabViewStyle.IndexDisplayMode {
        get { self[PageIndexDisplayModeKey.self] }
        set { self[PageIndexDisplayModeKey.self] = newValue }
    }

    /// Whether the tab views below show their tabs as pages, with no tab bar.
    var tabViewIsPaged: Bool {
        get { self[TabViewIsPagedKey.self] }
        set { self[TabViewIsPagedKey.self] = newValue }
    }
}

@available(OpenSwiftUI_v2_0, *)
extension View {
    /// Sets the style for the tab view within the current environment.
    nonisolated public func tabViewStyle<S>(_ style: S) -> some View where S: TabViewStyle {
        environment(\.tabViewIsPaged, S._isPaged)
            .environment(\.pageIndexDisplayMode, (style as? PageTabViewStyle)?.indexDisplayMode ?? .automatic)
    }
}
