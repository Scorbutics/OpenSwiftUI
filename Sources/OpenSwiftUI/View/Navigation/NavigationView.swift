//
//  NavigationView.swift
//  OpenSwiftUI
//
//  Status: WIP. The deprecated navigation container as an iPhone shows it: a stack, whatever its
//  style (motu oracle: `NavigationView` with `StackNavigationViewStyle` draws as `NavigationStack`;
//  an iPhone in portrait collapses columns to one stack).

/// A view for presenting a stack of views that represents a visible path in a navigation hierarchy.
@available(OpenSwiftUI_v1_0, *)
@available(*, deprecated, message: "use NavigationStack or NavigationSplitView instead")
public struct NavigationView<Content>: View where Content: View {
    var content: Content

    /// Creates a destination-based navigation view.
    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        NavigationStack { content }
    }
}

@available(*, unavailable)
extension NavigationView: Sendable {}

// MARK: - NavigationViewStyle

/// A specification for the appearance and interaction of a navigation view.
@available(OpenSwiftUI_v1_0, *)
@available(*, deprecated, message: "replace styled NavigationView with NavigationStack or NavigationSplitView instead")
public protocol NavigationViewStyle {}

/// The default navigation view style.
@available(OpenSwiftUI_v1_0, *)
@available(*, deprecated, message: "replace styled NavigationView with NavigationStack or NavigationSplitView instead")
public struct DefaultNavigationViewStyle: NavigationViewStyle, Sendable {
    public init() {}
}

/// A navigation view style represented by a view stack that only shows a single top view at a time.
@available(OpenSwiftUI_v1_0, *)
@available(*, deprecated, message: "replace stack-styled NavigationView with NavigationStack")
public struct StackNavigationViewStyle: NavigationViewStyle, Sendable {
    public init() {}
}

/// A navigation view style represented by a series of views in columns.
@available(OpenSwiftUI_v1_0, *)
@available(*, deprecated, message: "replace column-styled NavigationView with NavigationSplitView")
public struct ColumnNavigationViewStyle: NavigationViewStyle, Sendable {}

/// A navigation view style represented by a primary view stack that navigates to a detail view.
@available(OpenSwiftUI_v1_0, *)
@available(*, deprecated, message: "replace column-styled NavigationView with NavigationSplitView")
public struct DoubleColumnNavigationViewStyle: NavigationViewStyle, Sendable {
    public init() {}
}

@available(*, deprecated)
extension NavigationViewStyle where Self == DefaultNavigationViewStyle {
    /// The default navigation view style in the current context of the view being styled.
    public static var automatic: DefaultNavigationViewStyle { .init() }
}

@available(*, deprecated)
extension NavigationViewStyle where Self == StackNavigationViewStyle {
    /// A navigation view style represented by a view stack that only shows a single top view at a time.
    public static var stack: StackNavigationViewStyle { .init() }
}

@available(*, deprecated)
extension NavigationViewStyle where Self == ColumnNavigationViewStyle {
    /// A navigation view style represented by a series of views in columns.
    public static var columns: ColumnNavigationViewStyle { .init() }
}

@available(OpenSwiftUI_v1_0, *)
extension View {
    /// Sets the style for navigation views within this view. On an iPhone every style draws as a
    /// stack.
    @available(*, deprecated, message: "replace styled NavigationView with NavigationStack or NavigationSplitView instead")
    nonisolated public func navigationViewStyle<S>(_ style: S) -> some View where S: NavigationViewStyle {
        self
    }

    /// Hides the navigation bar for this view: `toolbar(.hidden, for: .navigationBar)`, as its
    /// deprecation says.
    @available(*, deprecated, message: "Use toolbar(.hidden)")
    nonisolated public func navigationBarHidden(_ hidden: Bool) -> some View {
        toolbar(hidden ? .hidden : .automatic, for: .navigationBar)
    }

    /// Sets the title in the navigation bar for this view (large at the top of a stack, as
    /// `navigationTitle(_:)`).
    @available(*, deprecated, renamed: "navigationTitle(_:)")
    nonisolated public func navigationBarTitle(_ title: Text) -> some View {
        navigationTitle(title)
    }

    @available(*, deprecated, renamed: "navigationTitle(_:)")
    nonisolated public func navigationBarTitle(_ titleKey: LocalizedStringKey) -> some View {
        navigationTitle(Text(titleKey))
    }

    @_disfavoredOverload
    @available(*, deprecated, renamed: "navigationTitle(_:)")
    nonisolated public func navigationBarTitle<S>(_ title: S) -> some View where S: StringProtocol {
        navigationTitle(Text(title))
    }

    /// Sets the title and its display mode in the navigation bar for this view.
    @available(*, deprecated, message: "Use navigationTitle(_:) with navigationBarTitleDisplayMode(_:)")
    nonisolated public func navigationBarTitle(_ title: Text, displayMode: NavigationBarItem.TitleDisplayMode) -> some View {
        navigationTitle(title).navigationBarTitleDisplayMode(displayMode)
    }

    @available(*, deprecated, message: "Use navigationTitle(_:) with navigationBarTitleDisplayMode(_:)")
    nonisolated public func navigationBarTitle(_ titleKey: LocalizedStringKey, displayMode: NavigationBarItem.TitleDisplayMode) -> some View {
        navigationTitle(Text(titleKey)).navigationBarTitleDisplayMode(displayMode)
    }

    @_disfavoredOverload
    @available(*, deprecated, message: "Use navigationTitle(_:) with navigationBarTitleDisplayMode(_:)")
    nonisolated public func navigationBarTitle<S>(_ title: S, displayMode: NavigationBarItem.TitleDisplayMode) -> some View where S: StringProtocol {
        navigationTitle(Text(title)).navigationBarTitleDisplayMode(displayMode)
    }
}
