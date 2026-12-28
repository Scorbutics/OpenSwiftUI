//
//  NavigationSplitView.swift
//  OpenSwiftUI
//
//  Written from the public interface and documentation of SwiftUI (MIT).
//  Status: WIP. On an iPhone (a compact width) a split view collapses into a stack showing its
//  sidebar, as the oracle draws it: the sidebar's content where a navigation stack's root would be,
//  what is chosen in a column showing the next one. The regular-width columns and their widths are not
//  laid out yet.
//

@_spi(Headless) public import OpenSwiftUICore

// MARK: - NavigationSplitView

/// A view that presents views in two or three columns, where selections in leading columns control
/// presentations in subsequent columns.
@available(OpenSwiftUI_v4_0, *)
public struct NavigationSplitView<Sidebar, Content, Detail>: View where Sidebar: View, Content: View, Detail: View {
    var sidebar: Sidebar
    var content: Content
    var detail: Detail
    var preferredColumn: Binding<NavigationSplitViewColumn>?

    /// Creates a three-column navigation split view.
    public init(
        @ViewBuilder sidebar: () -> Sidebar,
        @ViewBuilder content: () -> Content,
        @ViewBuilder detail: () -> Detail
    ) {
        self.sidebar = sidebar()
        self.content = content()
        self.detail = detail()
    }

    /// Creates a three-column navigation split view that enables programmatic control of leading
    /// columns' visibility.
    public init(
        columnVisibility: Binding<NavigationSplitViewVisibility>,
        @ViewBuilder sidebar: () -> Sidebar,
        @ViewBuilder content: () -> Content,
        @ViewBuilder detail: () -> Detail
    ) {
        self.init(sidebar: sidebar, content: content, detail: detail)
    }

    /// Creates a two-column navigation split view.
    public init(
        @ViewBuilder sidebar: () -> Sidebar,
        @ViewBuilder detail: () -> Detail
    ) where Content == EmptyView {
        self.init(sidebar: sidebar, content: { EmptyView() }, detail: detail)
    }

    /// Creates a two-column navigation split view that enables programmatic control of the
    /// sidebar's visibility.
    public init(
        columnVisibility: Binding<NavigationSplitViewVisibility>,
        @ViewBuilder sidebar: () -> Sidebar,
        @ViewBuilder detail: () -> Detail
    ) where Content == EmptyView {
        self.init(sidebar: sidebar, content: { EmptyView() }, detail: detail)
    }

    public var body: some View {
        NavigationSplitStack(sidebar: sidebar, content: content, detail: detail, preferredColumn: preferredColumn)
    }
}

extension NavigationSplitView {
    /// One view, whatever its body is made of: what holds it does not read it before it shows it.
    nonisolated public static func _makeViewList(view: _GraphValue<Self>, inputs: _ViewListInputs) -> _ViewListOutputs {
        .unaryViewList(view: view, inputs: inputs)
    }

    nonisolated public static func _viewListCount(inputs: _ViewListCountInputs) -> Int? { 1 }
}

@available(*, unavailable)
extension NavigationSplitView: Sendable {}

@available(OpenSwiftUI_v5_0, *)
extension NavigationSplitView {
    /// Creates a three-column navigation split view, with the column shown in a compact width.
    nonisolated public init(
        preferredCompactColumn: Binding<NavigationSplitViewColumn>,
        @ViewBuilder sidebar: () -> Sidebar,
        @ViewBuilder content: () -> Content,
        @ViewBuilder detail: () -> Detail
    ) {
        self.init(sidebar: sidebar, content: content, detail: detail)
        preferredColumn = preferredCompactColumn
    }

    /// Creates a three-column navigation split view, with the leading columns' visibility and the
    /// column shown in a compact width.
    nonisolated public init(
        columnVisibility: Binding<NavigationSplitViewVisibility>,
        preferredCompactColumn: Binding<NavigationSplitViewColumn>,
        @ViewBuilder sidebar: () -> Sidebar,
        @ViewBuilder content: () -> Content,
        @ViewBuilder detail: () -> Detail
    ) {
        self.init(sidebar: sidebar, content: content, detail: detail)
        preferredColumn = preferredCompactColumn
    }

    /// Creates a two-column navigation split view, with the column shown in a compact width.
    nonisolated public init(
        preferredCompactColumn: Binding<NavigationSplitViewColumn>,
        @ViewBuilder sidebar: () -> Sidebar,
        @ViewBuilder detail: () -> Detail
    ) where Content == EmptyView {
        self.init(sidebar: sidebar, content: { EmptyView() }, detail: detail)
        preferredColumn = preferredCompactColumn
    }

    /// Creates a two-column navigation split view, with the sidebar's visibility and the column
    /// shown in a compact width.
    nonisolated public init(
        columnVisibility: Binding<NavigationSplitViewVisibility>,
        preferredCompactColumn: Binding<NavigationSplitViewColumn>,
        @ViewBuilder sidebar: () -> Sidebar,
        @ViewBuilder detail: () -> Detail
    ) where Content == EmptyView {
        self.init(sidebar: sidebar, content: { EmptyView() }, detail: detail)
        preferredColumn = preferredCompactColumn
    }
}

// MARK: - The columns, one over the other

/// A split view on a phone: the sidebar, and what is chosen in it shows the next column, as a stack pushes it
/// (motu's recording of RoutingManager, run 52244870549: a folder of the sidebar, a link to its value, shows the
/// detail under a back button of the sidebar's title; the detail's own stack is the same one).
private struct NavigationSplitStack<Sidebar: View, Content: View, Detail: View>: View {
    var sidebar: Sidebar
    var content: Content
    var detail: Detail
    var preferredColumn: Binding<NavigationSplitViewColumn>?

    /// How many columns are shown over the sidebar.
    @State
    private var opened = 0

    private var hasContent: Bool { Content.self != EmptyView.self }

    private var preferred: Int? {
        switch preferredColumn?.wrappedValue.role {
        case nil: nil
        case .sidebar: 0
        case .content: 1
        case .detail: hasContent ? 2 : 1
        }
    }

    private func isOpen(_ count: Int) -> Binding<Bool> {
        let opened = $opened
        return Binding(get: { opened.wrappedValue >= count }, set: { opened.wrappedValue = $0 ? max(opened.wrappedValue, count) : min(opened.wrappedValue, count - 1) })
    }

    private func next(_ count: Int) -> NavigationSplitNext {
        let isOpen = isOpen(count)
        return NavigationSplitNext(isOpen: opened >= count, show: { isOpen.wrappedValue = $0 })
    }

    var body: some View {
        NavigationStack {
            sidebar
                .environment(\.navigationSplitNext, next(1))
                .navigationDestination(isPresented: isOpen(1)) {
                    if hasContent {
                        content
                            .environment(\.navigationSplitNext, next(2))
                            .navigationDestination(isPresented: isOpen(2)) { last }
                    } else {
                        last
                    }
                }
        }
        .onAppear { if let preferred { opened = preferred } }
        .onChange(of: preferred) { _, preferred in if let preferred { opened = preferred } }
        .onChange(of: opened) { _, opened in
            guard preferred != nil, preferred != opened else { return }
            preferredColumn?.wrappedValue = opened == 0 ? .sidebar : opened == 1 && hasContent ? .content : .detail
        }
    }

    private var last: some View {
        detail.environment(\.navigationSplitNext, nil).environment(\.isNavigationSplitDetail, true)
    }
}

/// The column after the one a view is in: whether it is shown, and shows it or goes back from it.
struct NavigationSplitNext {
    var isOpen: Bool
    var show: (Bool) -> Void
}

extension EnvironmentValues {
    @Entry var navigationSplitNext: NavigationSplitNext?
    /// In the last column: a stack there is the split view's own, whose back button leads to the column before.
    @Entry var isNavigationSplitDetail = false
    /// What the back button of the level a view is in does.
    @Entry var navigationBackAround: NavigationBack?
    /// Chooses a link's value in the list it is in: whether that is what the list is selected by.
    @Entry var listChoosesValue: ((AnyHashable) -> Bool)?
}

/// A split view's list and its next column: chosen in the list, it is shown; gone back from, nothing is.
struct NavigationSplitSelection: ViewModifier {
    var selection: ListRowSelection
    var next: NavigationSplitNext

    func body(content: Content) -> some View {
        content
            .onAppear { if selection.chosen() != nil { next.show(true) } }
            .onChange(of: selection.chosen()) { _, chosen in next.show(chosen != nil) }
            .onChange(of: next.isOpen) { _, isOpen in if !isOpen { selection.leave() } }
    }
}

/// Whether a stack in a level shows the level's bar itself.
struct NavigationBarTakenKey: PreferenceKey {
    static var defaultValue: Bool { false }

    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

// MARK: - NavigationSplitViewVisibility

/// The visibility of the leading columns in a navigation split view.
@available(OpenSwiftUI_v4_0, *)
public struct NavigationSplitViewVisibility: Equatable, Codable, Sendable {
    enum Role: String, Codable {
        case detailOnly
        case doubleColumn
        case all
        case automatic
    }

    var role: Role

    /// Hide the leading two columns of a three-column navigation split view, so that just the
    /// detail area shows.
    public static var detailOnly: NavigationSplitViewVisibility { .init(role: .detailOnly) }

    /// Show the content column and detail area of a three-column navigation split view, or the
    /// sidebar column and detail area of a two-column navigation split view.
    public static var doubleColumn: NavigationSplitViewVisibility { .init(role: .doubleColumn) }

    /// Show all the columns of a three-column navigation split view.
    public static var all: NavigationSplitViewVisibility { .init(role: .all) }

    /// Use the default leading column visibility for the current device.
    public static var automatic: NavigationSplitViewVisibility { .init(role: .automatic) }
}

// MARK: - NavigationSplitViewColumn

/// A view that represents a column in a navigation split view.
@available(OpenSwiftUI_v5_0, *)
public struct NavigationSplitViewColumn: Hashable, Sendable {
    enum Role: Hashable {
        case sidebar
        case content
        case detail
    }

    var role: Role

    public static var sidebar: NavigationSplitViewColumn { .init(role: .sidebar) }

    public static var content: NavigationSplitViewColumn { .init(role: .content) }

    public static var detail: NavigationSplitViewColumn { .init(role: .detail) }
}

// MARK: - NavigationSplitViewStyle

/// A type that specifies the appearance and interaction of navigation split views within a view
/// hierarchy.
@available(OpenSwiftUI_v4_0, *)
@MainActor
@preconcurrency
public protocol NavigationSplitViewStyle {
    associatedtype Body: View

    @ViewBuilder
    func makeBody(configuration: Configuration) -> Body

    typealias Configuration = NavigationSplitViewStyleConfiguration
}

/// The properties of a navigation split view instance.
@available(OpenSwiftUI_v4_0, *)
public struct NavigationSplitViewStyleConfiguration {}

@available(*, unavailable)
extension NavigationSplitViewStyleConfiguration: Sendable {}

/// A navigation split style that reduces the size of the detail content to make room when showing
/// the leading column or columns.
@available(OpenSwiftUI_v4_0, *)
public struct BalancedNavigationSplitViewStyle: NavigationSplitViewStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        EmptyView()
    }
}

/// A navigation split style that attempts to maintain the size of the detail content when hiding
/// or showing the leading columns.
@available(OpenSwiftUI_v4_0, *)
public struct ProminentDetailNavigationSplitViewStyle: NavigationSplitViewStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        EmptyView()
    }
}

/// A navigation split style that resolves its appearance automatically based on the current
/// context.
@available(OpenSwiftUI_v4_0, *)
public struct AutomaticNavigationSplitViewStyle: NavigationSplitViewStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        EmptyView()
    }
}

@available(OpenSwiftUI_v4_0, *)
extension NavigationSplitViewStyle where Self == AutomaticNavigationSplitViewStyle {
    public static var automatic: AutomaticNavigationSplitViewStyle { .init() }
}

@available(OpenSwiftUI_v4_0, *)
extension NavigationSplitViewStyle where Self == BalancedNavigationSplitViewStyle {
    public static var balanced: BalancedNavigationSplitViewStyle { .init() }
}

@available(OpenSwiftUI_v4_0, *)
extension NavigationSplitViewStyle where Self == ProminentDetailNavigationSplitViewStyle {
    public static var prominentDetail: ProminentDetailNavigationSplitViewStyle { .init() }
}

@available(OpenSwiftUI_v4_0, *)
extension View {
    /// Sets the style for navigation split views within this view (on an iPhone every style
    /// collapses to a stack).
    nonisolated public func navigationSplitViewStyle<S>(_ style: S) -> some View where S: NavigationSplitViewStyle {
        self
    }

    /// Sets a fixed, preferred width for the column containing this view.
    nonisolated public func navigationSplitViewColumnWidth(_ width: CGFloat) -> some View {
        self
    }

    /// Sets a flexible, preferred width for the column containing this view.
    nonisolated public func navigationSplitViewColumnWidth(
        min: CGFloat? = nil,
        ideal: CGFloat,
        max: CGFloat? = nil
    ) -> some View {
        self
    }
}
