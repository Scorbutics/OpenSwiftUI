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

    @State private var links = LinkHost()

    public var body: some View {
        stack
            .environment(\.linkHost, links)
            .onAppear { links.isShown = true }
            .onDisappear { links.isShown = false }
    }

    @ViewBuilder
    private var stack: some View {
        // Of several, the first is the sidebar's: the others are the columns an iPhone has no room for, until something
        // is chosen (rick-and-morty-app, run 51857508525).
        if let first = (content as? any SeveralViews)?.firstView {
            NavigationStack { first }
        } else {
            NavigationStack { content }
        }
    }
}

extension NavigationView {
    /// One view, whatever its body is made of: what holds it does not read it before it shows it.
    nonisolated public static func _makeViewList(view: _GraphValue<Self>, inputs: _ViewListInputs) -> _ViewListOutputs {
        .unaryViewList(view: view, inputs: inputs)
    }

    nonisolated public static func _viewListCount(inputs: _ViewListCountInputs) -> Int? { 1 }
}

@available(*, unavailable)
extension NavigationView: Sendable {}

/// Views written one after the other.
private protocol SeveralViews {
    var firstView: AnyView? { get }
}

extension TupleView: SeveralViews {
    fileprivate var firstView: AnyView? {
        func erased<V: View>(_ view: V) -> AnyView { AnyView(view) }
        return (Mirror(reflecting: value).children.first?.value as? any View).map { erased($0) }
    }
}

// MARK: - A link that goes

/// A navigation view, for the links in it: what a link pushed is popped once the link itself is gone (HabitTracker's rows
/// are known by their whole value, which its page changes, and iOS is back at the list: motu's ios-apps run 52938910073),
/// but not when the whole view is.
final class LinkHost {
    var isShown = false

    @MainActor
    func left(_ pop: @escaping @MainActor () -> Void) {
        // Once all that goes with the link has gone.
        Update.enqueueAction(reason: nil) { [self] in MainActor.assumeIsolated { if isShown { pop() } } }
    }
}

private struct LinkHostKey: EnvironmentKey {
    static var defaultValue: LinkHost? { nil }
}

extension EnvironmentValues {
    var linkHost: LinkHost? {
        get { self[LinkHostKey.self] }
        set { self[LinkHostKey.self] = newValue }
    }
}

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
