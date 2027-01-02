//
//  GlassToolbar.swift
//  OpenSwiftUI
//
//  Written from the public documentation of SwiftUI for iOS 26.
//  Status: WIP: every placement of ToolbarItemPlacement new in iOS 26 is where its nearest older one is.

@_spi(ForOpenSwiftUIOnly) @_spi(Headless) public import OpenSwiftUICore

/// How much room a spacer takes.
public struct SpacerSizing: Equatable, Sendable {
    var isFlexible: Bool

    /// All there is.
    public static let flexible = SpacerSizing(isFlexible: true)
    /// The system's own between two groups.
    public static let fixed = SpacerSizing(isFlexible: false)
}

extension ToolbarCustomizationOptions {
    /// The item is a space of the system's own between those beside it; or one of all the room there is.
    static var isFixedSpace: Self { Self(rawValue: 1 << 28) }
    static var isFlexibleSpace: Self { Self(rawValue: 1 << 29) }
    /// The item has no glass behind it.
    static var hasNoBackground: Self { Self(rawValue: 1 << 30) }
    /// Where the bar's search field is.
    static var isSearchField: Self { Self(rawValue: 1 << 27) }
}

/// A space between two items of a toolbar, which parts the glass behind them.
public struct ToolbarSpacer: ToolbarContent, CustomizableToolbarContent {
    var sizing: SpacerSizing
    var placement: ToolbarItemPlacement

    nonisolated public init(_ sizing: SpacerSizing = .flexible, placement: ToolbarItemPlacement = .automatic) {
        self.sizing = sizing
        self.placement = placement
    }

    public var body: some CustomizableToolbarContent {
        ToolbarItem(id: "_ToolbarSpacer", placement: placement) {
            if sizing.isFlexible { Spacer(minLength: 0) } else { Color.clear.frame(width: 0, height: 0) }
        }
        .defaultCustomization(.visible, options: sizing.isFlexible ? .isFlexibleSpace : .isFixedSpace)
    }
}

/// An item the system puts in a toolbar, placed by the app.
public struct DefaultToolbarItem: ToolbarContent, CustomizableToolbarContent {
    var kind: ToolbarDefaultItemKind
    var placement: ToolbarItemPlacement

    nonisolated public init(kind: ToolbarDefaultItemKind, placement: ToolbarItemPlacement = .automatic) {
        self.kind = kind
        self.placement = placement
    }

    public var body: some CustomizableToolbarContent {
        ToolbarItem(id: "_DefaultToolbarItem", placement: placement) { Color.clear.frame(width: 0, height: 0) }
            .defaultCustomization(.visible, options: kind.kind == .search ? .isSearchField : .isFixedSpace)
    }
}

extension ToolbarContent {
    /// Whether the items have the glass the others of the bar share.
    nonisolated public func sharedBackgroundVisibility(_ visibility: Visibility) -> some ToolbarContent {
        modifier(SharedBackgroundModifier(isHidden: visibility == .hidden))
    }
}

extension CustomizableToolbarContent {
    /// Whether the items have the glass the others of the bar share.
    nonisolated public func sharedBackgroundVisibility(_ visibility: Visibility) -> some CustomizableToolbarContent {
        modifier(SharedBackgroundModifier(isHidden: visibility == .hidden))
    }
}

/// What a toolbar's search does when it is not in use.
public struct SearchToolbarBehavior: Equatable, Sendable {
    var isMinimized: Bool

    /// The system's choice.
    public static var automatic: SearchToolbarBehavior { .init(isMinimized: false) }
    /// A button in place of the field.
    public static var minimize: SearchToolbarBehavior { .init(isMinimized: true) }
}

/// When a tab bar makes itself small.
public struct TabBarMinimizeBehavior: Hashable, Sendable {
    enum Kind: Sendable { case automatic, onScrollDown, onScrollUp, never }

    var kind: Kind

    /// The system's choice: never, on an iPhone.
    public static let automatic = TabBarMinimizeBehavior(kind: .automatic)
    /// As the page scrolls down.
    public static let onScrollDown = TabBarMinimizeBehavior(kind: .onScrollDown)
    /// As the page scrolls up.
    public static let onScrollUp = TabBarMinimizeBehavior(kind: .onScrollUp)
    /// At no time.
    public static let never = TabBarMinimizeBehavior(kind: .never)
}

/// Tells a tab bar which way its page is scrolled.
final class TabBarFollower {
    var turned: (Bool) -> Void = { _ in }
    var last: CGFloat?

    /// Once it has gone 10 points one way; at its top it has come back, whatever it did.
    func moved(_ offset: CGFloat) {
        guard let last else { self.last = max(0, offset); return }
        if offset <= 0 { self.last = 0; turned(false); return }
        guard abs(offset - last) >= 10 else { return }
        turned(offset > last)
        self.last = offset
    }
}

private struct TabBarFollowerKey: EnvironmentKey { static var defaultValue: TabBarFollower? { nil } }

extension EnvironmentValues {
    /// The tab bar that makes itself small as the page scrolls.
    var tabBarFollower: TabBarFollower? {
        get { self[TabBarFollowerKey.self] }
        set { self[TabBarFollowerKey.self] = newValue }
    }
}

/// Where the view at a tab view's bottom is.
public enum TabViewBottomAccessoryPlacement: Hashable, Sendable {
    /// In the tab bar made small.
    case inline
    /// Over the tab bar.
    case expanded
}

private struct SearchToolbarBehaviorKey: EnvironmentKey { static var defaultValue: SearchToolbarBehavior { .automatic } }
private struct TabBarMinimizeKey: EnvironmentKey { static var defaultValue: TabBarMinimizeBehavior { .automatic } }
private struct TabAccessoryKey: EnvironmentKey { static var defaultValue: AnyView? { nil } }
private struct TabAccessoryPlacementKey: EnvironmentKey { static var defaultValue: TabViewBottomAccessoryPlacement? { nil } }

extension EnvironmentValues {
    var searchToolbarBehavior: SearchToolbarBehavior {
        get { self[SearchToolbarBehaviorKey.self] }
        set { self[SearchToolbarBehaviorKey.self] = newValue }
    }

    var tabBarMinimizeBehavior: TabBarMinimizeBehavior {
        get { self[TabBarMinimizeKey.self] }
        set { self[TabBarMinimizeKey.self] = newValue }
    }

    /// The view over the tab bar.
    var tabViewBottomAccessory: AnyView? {
        get { self[TabAccessoryKey.self] }
        set { self[TabAccessoryKey.self] = newValue }
    }

    /// Where the view at the tab view's bottom is, in that view.
    public var tabViewBottomAccessoryPlacement: TabViewBottomAccessoryPlacement? {
        get { self[TabAccessoryPlacementKey.self] }
        set { self[TabAccessoryPlacementKey.self] = newValue }
    }
}

extension View {
    /// What the toolbar's search does when it is not in use.
    nonisolated public func searchToolbarBehavior(_ behavior: SearchToolbarBehavior) -> some View {
        environment(\.searchToolbarBehavior, behavior)
    }

    /// When the tab bar makes itself small.
    nonisolated public func tabBarMinimizeBehavior(_ behavior: TabBarMinimizeBehavior) -> some View {
        environment(\.tabBarMinimizeBehavior, behavior)
    }

    /// Puts a view over the tab bar.
    nonisolated public func tabViewBottomAccessory<Content>(@ViewBuilder content: () -> Content) -> some View where Content: View {
        tabViewBottomAccessory(isEnabled: true, content: content)
    }

    /// Puts a view over the tab bar, when it is enabled.
    nonisolated public func tabViewBottomAccessory<Content>(isEnabled: Bool, @ViewBuilder content: () -> Content) -> some View where Content: View {
        environment(\.tabViewBottomAccessory, isEnabled && Content.self != EmptyView.self ? AnyView(content()) : nil)
    }

    /// Puts a view at the bottom of the tab view's sidebar: an iPhone shows none.
    nonisolated public func tabViewSidebarBottomBar<Content>(@ViewBuilder content: () -> Content) -> some View where Content: View { self }

    /// Puts a view at the top of the tab view's sidebar: an iPhone shows none.
    nonisolated public func tabViewSidebarHeader<Content>(@ViewBuilder content: () -> Content) -> some View where Content: View { self }

    /// Puts a view at the end of the tab view's sidebar: an iPhone shows none.
    nonisolated public func tabViewSidebarFooter<Content>(@ViewBuilder content: () -> Content) -> some View where Content: View { self }

    /// The line under the navigation bar's title.
    nonisolated public func navigationSubtitle(_ subtitle: Text) -> some View {
        preference(key: NavigationSubtitleKey.self, value: subtitle)
    }

    /// The line under the navigation bar's title.
    nonisolated public func navigationSubtitle(_ subtitleKey: LocalizedStringKey) -> some View { navigationSubtitle(Text(subtitleKey)) }

    /// The line under the navigation bar's title.
    @_disfavoredOverload
    nonisolated public func navigationSubtitle<S>(_ subtitle: S) -> some View where S: StringProtocol { navigationSubtitle(Text(subtitle)) }
}

extension ToolbarItemPlacement {
    /// In place of the large title.
    public static let largeTitle = Self(role: .largeNavigationTitleAccessory)
    /// In place of the line under the title.
    public static let subtitle = Self(role: .largeNavigationTitleAccessory)
    /// In place of the line under the large title.
    public static let largeSubtitle = Self(role: .largeNavigationTitleAccessory)
}

/// What opens a tab view's search field (iOS 26).
public struct TabSearchActivation: Equatable, Sendable {
    var isSelection: Bool

    /// The system's choice.
    public static let automatic = TabSearchActivation(isSelection: false)
    /// Choosing the search's tab.
    public static let searchTabSelection = TabSearchActivation(isSelection: true)
}

/// How a symbol's layers are filled (iOS 26).
public struct SymbolColorRenderingMode: Hashable, Sendable {
    var isGradient: Bool

    /// Each in its colour.
    public static let flat = SymbolColorRenderingMode(isGradient: false)
    /// Each in its colour's gradient.
    public static let gradient = SymbolColorRenderingMode(isGradient: true)
}

extension View {
    /// Says what opens the search field of a tab view. Here it opens with a tap on the field, whatever is said.
    nonisolated public func tabViewSearchActivation(_ activation: TabSearchActivation) -> some View { self }

    /// Says how the symbols in the view are filled. Here each layer is in its colour.
    nonisolated public func symbolColorRenderingMode(_ mode: SymbolColorRenderingMode?) -> some View { self }
}

extension Image {
    /// Says how the symbol is filled. Here each layer is in its colour.
    public func symbolColorRenderingMode(_ mode: SymbolColorRenderingMode?) -> Image { self }
}
