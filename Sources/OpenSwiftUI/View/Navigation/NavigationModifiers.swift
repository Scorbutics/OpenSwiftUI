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
#if OPENSWIFTUI_OPENCOMBINE
import OpenCombine
#elseif canImport(Combine)
import Combine
#endif
public import OpenSwiftUICore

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
        let said = NavigationDestinationView.Said()
        return transformPreference(NavigationDestinationsKey.self) {
            // Said outside another for the same type, this one wins.
            $0.views[ObjectIdentifier(D.self)] = NavigationDestinationView(said: said) { value in (value.base as? D).map { AnyView(destination($0)) } }
        }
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
            .onChange(of: MadeDestination(destination)) { _, made in
                // (An item's: none once it is nil, when the page slides out as it was.)
                if let id = pushed, isPresented.wrappedValue, let destination = made.destination { push?.replace(id, AnyView(destination)) }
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

    /// The search field is placed in the middle of the toolbar (iOS 26).
    public static let toolbarPrincipal = SearchFieldPlacement(role: .toolbar)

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
        modifier(Searchable(text: text, isPresented: isPresented, prompt: prompt, placement: placement))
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
    var isPresented: Binding<Bool>?
    var prompt: Text?
    var placement: SearchFieldPlacement

    @Environment(\.submitActions)
    private var submitActions

    @Environment(\.isInNavigationLevel)
    private var isInLevel

    func body(content: Content) -> some View {
        let field = NavigationSearchField(
            text: text, prompt: prompt, placement: placement, isPresented: isPresented?.wrappedValue, edit: {
                text = $0
                submitActions.submit(.search)
            },
            binding: $text, submit: { submitActions.submit(.search) }, present: { isPresented?.wrappedValue = $0 }
        )
        if isInLevel {
            content.preference(key: NavigationSearchKey.self, value: field)
        } else {
            // Asked of a stack from around it: its first screen has the field (ember-hackernews on iOS, run 51686305829).
            content
                .preference(key: NavigationSearchKey.self, value: field)
                .environment(\.navigationSearchAround, field)
        }
    }
}

extension EnvironmentValues {
    /// The search field asked for around a navigation stack.
    @Entry var navigationSearchAround: NavigationSearchField?
    /// Whether a view is in a stack's screen, whose bar is its own.
    @Entry var isInNavigationLevel = false
    /// Whether another level of its stack is over the view's, or slides over it.
    @Entry var isInCoveredLevel = false
}

/// What `searchable` asks of the navigation stack around it: a field, with its text and prompt, where
/// its placement puts it. Outside a stack it shows nothing (the oracle, capture 50331892333:
/// View.searchable(text:placement:prompt:) on a text alone, laid out as without it).
struct NavigationSearchField: Equatable {
    var text: String
    var prompt: Text?
    var placement: SearchFieldPlacement
    /// Whether its owner has it searching, when they have a say.
    var isPresented: Bool?
    /// Takes a new text, as typed, and searches for it.
    var edit: ((String) -> Void)?
    /// The text the keyboard changes, what its search key does, and who is told that the searching begins and ends.
    var binding: Binding<String> = .constant("")
    var submit: () -> Void = {}
    var present: (Bool) -> Void = { _ in }

    /// Whether the field is in the bar's drawer, under the bar: on iPhone, wherever it is asked for (the automatic
    /// placement's; the toolbar's in motu's recording of OpenScanner, run 51474481705).
    var isInDrawer: Bool {
        switch placement.role {
        case .automatic, .navigationBarDrawer, .toolbar, .sidebar: true
        }
    }

    /// Whether iOS 26 has it at the page's end: it was not asked for in the bar's drawer.
    var isBelow: Bool {
        switch placement.role {
        case .automatic, .toolbar: true
        case .navigationBarDrawer, .sidebar: false
        }
    }

    /// Whether a page pushed with it has it out of sight until its content is pulled down (`NavigationBarDrawerDisplayMode`'s
    /// documentation: `automatic` hides it as the content scrolls).
    var isPulledOut: Bool {
        if case .navigationBarDrawer(let mode) = placement.role, mode.role == .always { false } else { true }
    }

    static func == (lhs: NavigationSearchField, rhs: NavigationSearchField) -> Bool {
        lhs.text == rhs.text && lhs.prompt == rhs.prompt && lhs.isInDrawer == rhs.isInDrawer && lhs.isPresented == rhs.isPresented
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
    /// Registers a handler to invoke in response to a URL that your app receives: here, one of its own schemes
    /// that it opens itself.
    nonisolated public func onOpenURL(perform action: @escaping (URL) -> ()) -> some View {
        onReceive(HeadlessOwnURLs.opened, perform: action)
    }
}

/// The URLs the app opens that are its own: of a scheme its Info.plist says (`CFBundleURLTypes`), which iOS gives
/// back to it (motu's recording of Voyager, run 52244870549: `openURL` of its own scheme shows the page it leads to).
enum HeadlessOwnURLs {
    nonisolated(unsafe) static let opened = PassthroughSubject<URL, Never>()

    static func open(_ url: URL, schemes: [String] = declared) -> Bool {
        guard let scheme = url.scheme?.lowercased(), schemes.contains(scheme) else { return false }
        opened.send(url)
        return true
    }

    private static var declared: [String] {
        let types = Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]] ?? []
        return types.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }.map { $0.lowercased() }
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
    /// A Boolean value that indicates when the user is searching.
    public internal(set) var isSearching: Bool {
        get { self[IsSearchingKey.self] }
        set { self[IsSearchingKey.self] = newValue }
    }

    /// An action that ends the current search interaction.
    public internal(set) var dismissSearch: DismissSearchAction {
        get { self[DismissSearchKey.self] }
        set { self[DismissSearchKey.self] = newValue }
    }
}

private struct DismissSearchKey: EnvironmentKey {
    static var defaultValue: DismissSearchAction { DismissSearchAction() }
}

/// An action that can end a search interaction.
@available(OpenSwiftUI_v3_0, *)
@MainActor
@preconcurrency
public struct DismissSearchAction {
    /// What ends the search, the same for as long as its page is: an environment that changed with each of the page's
    /// bodies would have a sheet's presentation in it made again in the frame that ends it.
    final class Search {
        nonisolated init() {}
        var dismiss: () -> Void = {}
    }

    var search: Search?

    nonisolated init(search: Search? = nil) { self.search = search }

    /// Dismisses the current search operation, if any.
    public func callAsFunction() { search?.dismiss() }
}

@available(*, unavailable)
extension DismissSearchAction: Sendable {}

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
