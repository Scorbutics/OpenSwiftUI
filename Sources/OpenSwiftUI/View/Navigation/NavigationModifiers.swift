//
//  NavigationModifiers.swift
//  OpenSwiftUI
//
//  Written from the public interface and documentation of SwiftUI (MIT).
//  Status: modifiers that configure a container above the view (a navigation stack's bar, a list
//  row's swipe actions, a search field) or a destination that is not presented. They are declared
//  and leave the view as it is, which is how the oracle draws a view outside such a container. The
//  containers do not read them yet.
//

public import Foundation
public import OpenSwiftUICore

// MARK: - Swipe actions

@available(OpenSwiftUI_v3_0, *)
extension View {
    /// Adds custom swipe actions to a row in a list.
    nonisolated public func swipeActions<T>(
        edge: HorizontalEdge = .trailing,
        allowsFullSwipe: Bool = true,
        @ViewBuilder content: () -> T
    ) -> some View where T: View {
        self
    }
}

// MARK: - Container background

/// The placement of a container background.
@available(OpenSwiftUI_v5_0, *)
public struct ContainerBackgroundPlacement: Sendable, Hashable {
    enum Role: Hashable, Sendable { case navigation, navigationSplitView }

    let role: Role

    /// A background placement inside a navigation stack or navigation split view column.
    public static let navigation = ContainerBackgroundPlacement(role: .navigation)

    /// A background placement inside a navigation split view.
    public static let navigationSplitView = ContainerBackgroundPlacement(role: .navigationSplitView)
}

@available(OpenSwiftUI_v5_0, *)
extension View {
    /// Sets the container background of the enclosing container using a view.
    nonisolated public func containerBackground<V>(
        for container: ContainerBackgroundPlacement,
        alignment: Alignment = .center,
        @ViewBuilder content: () -> V
    ) -> some View where V: View {
        self
    }

    /// Sets the container background of the enclosing container using a shape style.
    nonisolated public func containerBackground<S>(
        _ style: S,
        for container: ContainerBackgroundPlacement
    ) -> some View where S: ShapeStyle {
        self
    }
}

// MARK: - Navigation bar and destinations

@available(OpenSwiftUI_v1_0, *)
extension View {
    /// Hides the navigation bar back button for the view.
    nonisolated public func navigationBarBackButtonHidden(_ hidesBackButton: Bool = true) -> some View {
        transformPreference(NavigationBackButtonHiddenKey.self) { $0 = $0 || hidesBackButton }
    }
}

@available(OpenSwiftUI_v4_0, *)
extension View {
    /// Associates a destination view with a binding that can be used to push the view onto a
    /// navigation stack.
    nonisolated public func navigationDestination<V>(
        isPresented: Binding<Bool>,
        @ViewBuilder destination: () -> V
    ) -> some View where V: View {
        modifier(PresentedDestination(isPresented: isPresented, destination: destination()))
    }

    /// Associates a destination view with a presented data type for use within a navigation stack.
    nonisolated public func navigationDestination<D, C>(
        for data: D.Type,
        @ViewBuilder destination: @escaping (D) -> C
    ) -> some View where D: Hashable, C: View {
        modifier(ValueDestination(destination: destination))
    }

    /// Associates a destination view with a bound value for use within a navigation stack.
    nonisolated public func navigationDestination<D, C>(
        item: Binding<D?>,
        @ViewBuilder destination: @escaping (D) -> C
    ) -> some View where D: Hashable, C: View {
        modifier(PresentedDestination(
            isPresented: Binding(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } }),
            destination: item.wrappedValue.map { destination($0) }
        ))
    }
}

/// `navigationDestination(for:destination:)`: tells the stack what to show for its values.
private struct ValueDestination<D: Hashable, Destination: View>: ViewModifier {
    var destination: (D) -> Destination

    func body(content: Content) -> some View {
        let entry = NavigationDestinationsKey.Entry(version: PresentationCounters.nextVersion()) { [destination] value in
            (value.base as? D).map { AnyView(destination($0)) }
        }
        content.transformPreference(NavigationDestinationsKey.self) { $0[ObjectIdentifier(D.self)] = entry }
    }
}

/// `navigationDestination(isPresented:destination:)`: pushed while the binding is true.
private struct PresentedDestination<Destination: View>: ViewModifier {
    var isPresented: Binding<Bool>
    var destination: Destination

    @Environment(\.navigationPush)
    private var push

    @State private var pushed: Int?

    func body(content: Content) -> some View {
        content
            .onAppear { if isPresented.wrappedValue, pushed == nil { show(animated: false) } }
            .onChange(of: isPresented.wrappedValue) { _, presented in
                if presented, pushed == nil {
                    show(animated: true)
                } else if !presented, let id = pushed {
                    pushed = nil
                    push?.pop(id)
                }
            }
    }

    private func show(animated: Bool) {
        guard let push else { return }
        let isPresented = isPresented
        let state = $pushed
        pushed = push.push(AnyView(destination), animated) {
            state.wrappedValue = nil
            if isPresented.wrappedValue { isPresented.wrappedValue = false }
        }
    }
}

// MARK: - Search

/// The placement of a search field in a view hierarchy.
@available(OpenSwiftUI_v3_0, *)
public struct SearchFieldPlacement: Sendable {
    enum Role: Sendable { case automatic, toolbar, sidebar, navigationBarDrawer(NavigationBarDrawerDisplayMode) }

    let role: Role

    /// A type that defines how the navigation bar drawer displays the search field.
    public struct NavigationBarDrawerDisplayMode: Sendable {
        enum Role: Sendable { case automatic, always }

        let role: Role

        /// Display the search field when the content scrolls, as the system decides.
        public static let automatic = NavigationBarDrawerDisplayMode(role: .automatic)

        /// Always display the search field regardless of the scroll activity.
        public static let always = NavigationBarDrawerDisplayMode(role: .always)
    }

    /// The search field is placed automatically depending on the platform.
    public static let automatic = SearchFieldPlacement(role: .automatic)

    /// The search field is placed in the toolbar.
    public static let toolbar = SearchFieldPlacement(role: .toolbar)

    /// The search field is placed in the sidebar of a navigation view.
    public static let sidebar = SearchFieldPlacement(role: .sidebar)

    /// The search field is placed in a drawer of the navigation bar.
    public static let navigationBarDrawer = SearchFieldPlacement(role: .navigationBarDrawer(.automatic))

    /// The search field is placed in a drawer of the navigation bar, displayed as the mode says.
    public static func navigationBarDrawer(displayMode: NavigationBarDrawerDisplayMode) -> SearchFieldPlacement {
        SearchFieldPlacement(role: .navigationBarDrawer(displayMode))
    }
}

@available(OpenSwiftUI_v3_0, *)
extension View {
    /// Marks this view as searchable, which configures the display of a search field.
    nonisolated public func searchable(
        text: Binding<String>,
        placement: SearchFieldPlacement = .automatic,
        prompt: Text? = nil
    ) -> some View {
        modifier(Searchable(text: text, prompt: prompt, placement: placement))
    }

    /// Marks this view as searchable, which configures the display of a search field.
    nonisolated public func searchable(
        text: Binding<String>,
        placement: SearchFieldPlacement = .automatic,
        prompt: LocalizedStringKey
    ) -> some View {
        searchable(text: text, placement: placement, prompt: Text(prompt))
    }

    /// Marks this view as searchable, which configures the display of a search field.
    @_disfavoredOverload
    nonisolated public func searchable<S>(
        text: Binding<String>,
        placement: SearchFieldPlacement = .automatic,
        prompt: S
    ) -> some View where S: StringProtocol {
        searchable(text: text, placement: placement, prompt: Text(prompt))
    }
}

@available(OpenSwiftUI_v5_0, *)
extension View {
    /// Marks this view as searchable with programmatic presentation of the search field.
    nonisolated public func searchable(
        text: Binding<String>,
        isPresented: Binding<Bool>,
        placement: SearchFieldPlacement = .automatic,
        prompt: Text? = nil
    ) -> some View {
        searchable(text: text, placement: placement, prompt: prompt)
    }

    /// Marks this view as searchable with programmatic presentation of the search field.
    nonisolated public func searchable(
        text: Binding<String>,
        isPresented: Binding<Bool>,
        placement: SearchFieldPlacement = .automatic,
        prompt: LocalizedStringKey
    ) -> some View {
        searchable(text: text, isPresented: isPresented, placement: placement, prompt: Text(prompt))
    }

    /// Marks this view as searchable with programmatic presentation of the search field.
    @_disfavoredOverload
    nonisolated public func searchable<S>(
        text: Binding<String>,
        isPresented: Binding<Bool>,
        placement: SearchFieldPlacement = .automatic,
        prompt: S
    ) -> some View where S: StringProtocol {
        searchable(text: text, isPresented: isPresented, placement: placement, prompt: Text(prompt))
    }
}

// MARK: - The search field a stack shows

private struct Searchable: ViewModifier {
    @Binding var text: String
    var prompt: Text?
    var placement: SearchFieldPlacement

    @Environment(\.submitActions)
    private var submitActions

    func body(content: Content) -> some View {
        content.preference(key: NavigationSearchKey.self, value: NavigationSearchField(
            text: text, prompt: prompt, placement: placement, edit: {
                text = $0
                submitActions.submit(.search)
            }
        ))
    }
}

/// What `searchable` asks of the navigation stack around it: a field, with its text and prompt, where
/// its placement puts it. Outside a stack it shows nothing (the oracle, capture 50331892333:
/// View.searchable(text:placement:prompt:) on a text alone, laid out as without it).
struct NavigationSearchField: Equatable {
    var text: String
    var prompt: Text?
    var placement: SearchFieldPlacement
    /// Takes a new text, as typed, and searches for it.
    var edit: ((String) -> Void)?

    /// Whether the field is in the bar's drawer, under the bar (on iPhone, the automatic
    /// placement's too).
    var isInDrawer: Bool {
        switch placement.role {
        case .automatic, .navigationBarDrawer: true
        case .toolbar, .sidebar: false
        }
    }

    static func == (lhs: NavigationSearchField, rhs: NavigationSearchField) -> Bool {
        lhs.text == rhs.text && lhs.prompt == rhs.prompt && lhs.isInDrawer == rhs.isInDrawer
    }
}

struct NavigationSearchKey: PreferenceKey {
    static var defaultValue: NavigationSearchField? { nil }

    static func reduce(value: inout NavigationSearchField?, nextValue: () -> NavigationSearchField?) {
        value = value ?? nextValue()
    }
}

// MARK: - Opening URLs

#if !canImport(Darwin)
@available(OpenSwiftUI_v2_0, *)
extension View {
    /// Registers a handler to invoke in response to a URL that your app receives. Without a scene
    /// that receives URLs on this platform, the handler is not called.
    nonisolated public func onOpenURL(perform action: @escaping (URL) -> ()) -> some View {
        self
    }
}
#endif

// MARK: - Title display mode

/// A configuration for a navigation bar that represents a view at the top of a navigation stack.
@available(OpenSwiftUI_v1_0, *)
public struct NavigationBarItem: Sendable {
    /// A style for displaying the title of a navigation bar.
    public enum TitleDisplayMode: Sendable {
        /// Inherit the display mode from the previous navigation item.
        case automatic
        /// Display the title within the standard bounds of the navigation bar.
        case inline
        /// Display a large title within an expanded navigation bar.
        case large
    }
}

@available(OpenSwiftUI_v1_0, *)
extension View {
    /// Configures the title display mode for this view.
    nonisolated public func navigationBarTitleDisplayMode(
        _ displayMode: NavigationBarItem.TitleDisplayMode
    ) -> some View {
        let mode: ToolbarTitleDisplayMode = switch displayMode {
        case .automatic: .automatic
        case .inline: .inline
        case .large: .large
        }
        return transformPreference(NavigationTitleKey.self) { value in
            NavigationTitleKey.reduce(value: &value) { NavigationTitleStorage(titleMode: mode) }
        }
    }
}

// MARK: - isSearching

private struct IsSearchingKey: EnvironmentKey {
    static var defaultValue: Bool { false }
}

@available(OpenSwiftUI_v3_0, *)
extension EnvironmentValues {
    /// A Boolean value that indicates when the user is searching (nothing searches here yet: never).
    public var isSearching: Bool {
        self[IsSearchingKey.self]
    }
}

// MARK: - Search tokens

// The field shows its text; the tokens in it, and the ones it suggests, are not drawn.
@available(OpenSwiftUI_v4_0, *)
extension View {
    /// Marks this view as searchable with text and tokens.
    nonisolated public func searchable<C, T>(
        text: Binding<String>, tokens: Binding<C>, placement: SearchFieldPlacement = .automatic, prompt: Text? = nil,
        @ViewBuilder token: @escaping (C.Element) -> T
    ) -> some View where C: RandomAccessCollection, C: RangeReplaceableCollection, T: View, C.Element: Identifiable {
        searchable(text: text, placement: placement, prompt: prompt)
    }

    /// Marks this view as searchable with text, tokens, and suggestions.
    nonisolated public func searchable<C, T>(
        text: Binding<String>, tokens: Binding<C>, suggestedTokens: Binding<C>, placement: SearchFieldPlacement = .automatic, prompt: Text? = nil,
        @ViewBuilder token: @escaping (C.Element) -> T
    ) -> some View where C: RandomAccessCollection, C: RangeReplaceableCollection, T: View, C.Element: Identifiable {
        searchable(text: text, placement: placement, prompt: prompt)
    }

    /// Marks this view as searchable with text and tokens, as well as programmatic presentation.
    nonisolated public func searchable<C, T>(
        text: Binding<String>, tokens: Binding<C>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic, prompt: Text? = nil,
        @ViewBuilder token: @escaping (C.Element) -> T
    ) -> some View where C: RandomAccessCollection, C: RangeReplaceableCollection, T: View, C.Element: Identifiable {
        searchable(text: text, isPresented: isPresented, placement: placement, prompt: prompt)
    }

    /// Marks this view as searchable with text, tokens, and suggestions, as well as programmatic presentation.
    nonisolated public func searchable<C, T>(
        text: Binding<String>, tokens: Binding<C>, suggestedTokens: Binding<C>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic,
        prompt: Text? = nil, @ViewBuilder token: @escaping (C.Element) -> T
    ) -> some View where C: RandomAccessCollection, C: RangeReplaceableCollection, T: View, C.Element: Identifiable {
        searchable(text: text, isPresented: isPresented, placement: placement, prompt: prompt)
    }
}
