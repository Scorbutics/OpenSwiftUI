//
//  BarScroll.swift
//  OpenSwiftUI
//
//  Status: WIP. What a scroll view tells the bars over it, and the background they then draw.

import Foundation
@_spi(Headless) package import OpenSwiftUICore

/// How a scroll view tells the navigation bar over it how far its content is scrolled from its top.
final class BarScroll {
    var moved: (CGFloat) -> Void = { _ in }
    /// What a large title takes of the content's first scrolling.
    var titleHeight: CGFloat = 0
}

private struct NavigationBarScrollKey: EnvironmentKey {
    static var defaultValue: BarScroll? { nil }
}

private struct NavigationBarCollapseKey: EnvironmentKey {
    static var defaultValue: CGFloat { 0 }
}

private struct IsUnderLargeTitleKey: EnvironmentKey {
    static var defaultValue: Bool { false }
}

private struct NavigationSpanKey: EnvironmentKey {
    static var defaultValue: ClosedRange<CGFloat>? { nil }
}

private struct TabBarTopKey: EnvironmentKey {
    static var defaultValue: CGFloat? { nil }
}

private struct IsInNavigationPageKey: EnvironmentKey {
    static var defaultValue: Bool { false }
}

/// Whether a scroll view's content goes on under the bar at the window's bottom, past where it is
/// scrolled to: a tab bar over it then has a background.
struct ContentUnderBottomBarKey: PreferenceKey {
    static var defaultValue: Bool { false }

    static func reduce(value: inout Bool, nextValue: () -> Bool) {
        value = value || nextValue()
    }
}

/// A navigation stack's page, as its views see it.
final class NavigationPageRoot {
    /// Whether it is of one view, not of several one under the other.
    var isOneView = false
}

private struct NavigationPageRootKey: EnvironmentKey {
    static var defaultValue: NavigationPageRoot? { nil }
}

extension EnvironmentValues {
    /// The page this view is in.
    var navigationPageRoot: NavigationPageRoot? {
        get { self[NavigationPageRootKey.self] }
        set { self[NavigationPageRootKey.self] = newValue }
    }

    /// The navigation bar over this view, for the scroll view it follows.
    var navigationBarScroll: BarScroll? {
        get { self[NavigationBarScrollKey.self] }
        set { self[NavigationBarScrollKey.self] = newValue }
    }

    /// How much of its large title the navigation bar has given up to the scrolled content.
    var navigationBarCollapse: CGFloat {
        get { self[NavigationBarCollapseKey.self] }
        set { self[NavigationBarCollapseKey.self] = newValue }
    }

    /// Whether the navigation bar over this view has a large title, shown or scrolled away.
    var isUnderLargeTitle: Bool {
        get { self[IsUnderLargeTitleKey.self] }
        set { self[IsUnderLargeTitleKey.self] = newValue }
    }

    /// From where to where in the window a navigation stack's page keeps clear of its bars.
    var navigationSpan: ClosedRange<CGFloat>? {
        get { self[NavigationSpanKey.self] }
        set { self[NavigationSpanKey.self] = newValue }
    }

    /// Where the bar of the tabs a page is in begins in the window.
    var tabBarTop: CGFloat? {
        get { self[TabBarTopKey.self] }
        set { self[TabBarTopKey.self] = newValue }
    }

    /// Whether this view is in a navigation stack's page.
    var isInNavigationPage: Bool {
        get { self[IsInNavigationPageKey.self] }
        set { self[IsInNavigationPageKey.self] = newValue }
    }
}

/// The background of a bar as its page asked for it (`toolbarBackground(_:for:)`, `toolbarBackgroundVisibility(_:for:)`),
/// as Apple documents them: shown always, never, or while content is under the bar; in the page's own style, else the
/// app's for every bar, else what a bar draws. (The oracle: HabitCurrent-SwiftUI-iOS, motu's ios-apps run 52938910073, a
/// tab bar said to be visible in `.ultraThickMaterial` over a page that does not scroll: 244 over white, its line at 178.)
struct BarFill: View {
    var asked: ToolbarAppearanceConfiguration?
    /// Whether content is under the bar.
    var isCovered: Bool
    /// The app's own, for every bar, at the scroll edge or not.
    var look: Color?
    var edge: VerticalEdge

    static func isShown(_ asked: ToolbarAppearanceConfiguration?, isCovered: Bool) -> Bool {
        switch asked?.backgroundVisibility.role ?? .automatic {
        case .visible: true
        case .hidden: false
        case .automatic, .visibleOnScroll: isCovered
        }
    }

    /// The scheme of what is on the bar, while its background shows.
    static func scheme(_ asked: ToolbarAppearanceConfiguration?, isCovered: Bool) -> ColorScheme? {
        isShown(asked, isCovered: isCovered) ? asked?.colorScheme : nil
    }

    var body: some View {
        if asked?.backgroundVisibility.role == .hidden {
            EmptyView()
        } else if Self.isShown(asked, isCovered: isCovered), let style = asked?.background {
            Rectangle().fill(style).opacity(asked?.backgroundOpacity ?? 1)
                .overlay(alignment: edge == .top ? .top : .bottom) { BarLine(edge: edge) }
                .environmentScheme(asked?.colorScheme)
                .accessibilityHidden(true)
        } else if let look {
            look
        } else if _HeadlessLook.isGlass, asked?.backgroundVisibility.role != .visible {
            if Self.isShown(asked, isCovered: isCovered) { GlassEdge(edge: edge == .top ? .bottom : .top) }
        } else if Self.isShown(asked, isCovered: isCovered) {
            BarBackground(edge: edge).environmentScheme(asked?.colorScheme)
        }
    }
}

extension View {
    @ViewBuilder
    func environmentScheme(_ scheme: ColorScheme?) -> some View {
        transformEnvironment(\.colorScheme) { if let scheme { $0 = scheme } }
    }
}

/// The line outside a bar's edge.
private struct BarLine: View {
    var edge: VerticalEdge
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        (colorScheme == .dark ? Color.white.opacity(0.15) : Color.black.opacity(0.3))
            .frame(height: BarBackground.line)
            .offset(y: edge == .top ? -BarBackground.line : BarBackground.line)
    }
}

/// What a bar draws behind its items while content is under it: that content blurred and tinted, and a
/// line a third of a point thick outside its edge (the oracle, motu's TabBarProbe and ScrollEdgeProbe,
/// capture 51113133664). The blur, 24 points, the saturation, 1.6, and the tint, #FBFBFB at 86 %, are
/// fitted to its two bars over yellow and white rows, 3 levels of 255 off on average; other colours under
/// them, and the dark tint, are not measured.
struct BarBackground: View {
    /// The bar's edge towards the content, where its line is; without one, no line.
    var edge: VerticalEdge?

    static let line: CGFloat = 1.0 / 3

    @Environment(\.colorScheme)
    private var colorScheme

    var body: some View {
        let tint = colorScheme == .dark ? 29.0 / 255 : 251.0 / 255
        ZStack {
            BackdropView(effect: BackdropEffect(color: .clear, filters: [.blur(BlurStyle(radius: 24, isOpaque: true)), .saturation(1.6)]))
            Color(red: tint, green: tint, blue: tint, opacity: 0.86)
        }
        .overlay(alignment: edge == .top ? .top : .bottom) {
            if let edge { BarLine(edge: edge) }
        }
        .accessibilityHidden(true)
    }
}
