//
//  SystemModifiers.swift
//  OpenSwiftUI
//
//  Written from the public interface and documentation of SwiftUI (MIT).
//  Status: what an app asks of the system around its views. What a headless iPhone does with each is said beside it.
//

public import Foundation
#if OPENSWIFTUI_OPENCOMBINE
public import OpenCombine
#else
public import Combine
#endif
@_spi(ForOpenSwiftUIOnly)
public import OpenSwiftUICore

// MARK: - The status bar and the screen's edges

@available(OpenSwiftUI_v1_0, *)
extension View {
    /// Sets the visibility of the status bar. A host draws none.
    nonisolated public func statusBarHidden(_ hidden: Bool = true) -> some View { self }

    /// Adds padding to the specified edges of this view using an amount that's appropriate for the current scene.
    nonisolated public func scenePadding(_ edges: Edge.Set = .all) -> some View { padding(edges, 16) }

    /// Adds a specified kind of padding to the specified edges of this view.
    nonisolated public func scenePadding(_ padding: ScenePadding, edges: Edge.Set = .all) -> some View { self.padding(edges, 16) }
}

/// The padding used to space a view from its containing scene.
@available(OpenSwiftUI_v3_0, *)
public struct ScenePadding: Equatable, Sendable {
    private var isMinimum = true

    /// The minimum scene padding value.
    public static let minimum = ScenePadding()
}

// MARK: - Toolbars

/// The purpose of content that populates the toolbar.
@available(OpenSwiftUI_v4_0, *)
public struct ToolbarRole: Sendable {
    private enum Kind { case automatic, navigationStack, browser, editor }
    private var kind: Kind

    public static var automatic: ToolbarRole { .init(kind: .automatic) }
    public static var navigationStack: ToolbarRole { .init(kind: .navigationStack) }
    public static var browser: ToolbarRole { .init(kind: .browser) }
    public static var editor: ToolbarRole { .init(kind: .editor) }
}

@available(OpenSwiftUI_v4_0, *)
extension View {
    /// Configures the semantic role for the content populating the toolbar. An iPhone's bar is the same in each but
    /// where its title is (not done).
    nonisolated public func toolbarRole(_ role: ToolbarRole) -> some View { self }
}

// MARK: - Search

/// The ways that searchable modifiers can show or hide search scopes.
@available(OpenSwiftUI_v4_4, *)
public struct SearchScopeActivation {
    private enum Kind { case automatic, onTextEntry, onSearchPresentation }
    private var kind: Kind

    public static var automatic: SearchScopeActivation { .init(kind: .automatic) }
    public static var onTextEntry: SearchScopeActivation { .init(kind: .onTextEntry) }
    public static var onSearchPresentation: SearchScopeActivation { .init(kind: .onSearchPresentation) }
}

@available(*, unavailable)
extension SearchScopeActivation: Sendable {}

@available(OpenSwiftUI_v4_0, *)
extension View {
    /// Configures the search scopes for this view. NOT DRAWN: the segmented control under an active field.
    nonisolated public func searchScopes<V, S>(_ scope: Binding<V>, @ViewBuilder scopes: () -> S) -> some View where V: Hashable, S: View { self }

    /// Configures the search scopes for this view with the specified activation strategy. NOT DRAWN.
    nonisolated public func searchScopes<V, S>(_ scope: Binding<V>, activation: SearchScopeActivation, @ViewBuilder _ scopes: () -> S) -> some View where V: Hashable, S: View { self }

    /// Configures the search suggestions for this view. NOT DRAWN: the rows over the content of an active search.
    nonisolated public func searchSuggestions<S>(@ViewBuilder _ suggestions: () -> S) -> some View where S: View { self }

    /// Configures how to display search suggestions within this view.
    nonisolated public func searchSuggestions(_ visibility: Visibility, for placements: SearchSuggestionsPlacement.Set) -> some View { self }

    /// Marks this view as searchable with text and suggestions. The suggestions are NOT DRAWN.
    nonisolated public func searchable<S>(text: Binding<String>, placement: SearchFieldPlacement = .automatic, prompt: Text? = nil, @ViewBuilder suggestions: () -> S) -> some View where S: View {
        searchable(text: text, placement: placement, prompt: prompt)
    }

    /// Marks this view as searchable with text and suggestions. The suggestions are NOT DRAWN.
    nonisolated public func searchable<S>(text: Binding<String>, placement: SearchFieldPlacement = .automatic, prompt: LocalizedStringKey, @ViewBuilder suggestions: () -> S) -> some View where S: View {
        searchable(text: text, placement: placement, prompt: prompt)
    }

    /// Marks this view as searchable with text and suggestions. The suggestions are NOT DRAWN.
    @_disfavoredOverload
    nonisolated public func searchable<V, S>(text: Binding<String>, placement: SearchFieldPlacement = .automatic, prompt: S, @ViewBuilder suggestions: () -> V) -> some View where V: View, S: StringProtocol {
        searchable(text: text, placement: placement, prompt: prompt)
    }

    /// Associates a fully formed string with the value of this view when used as a search suggestion.
    nonisolated public func searchCompletion(_ completion: String) -> some View { self }

    /// Modifies this view by binding the focus state of the search field: it is not told of it.
    nonisolated public func searchFocused(_ binding: FocusState<Bool>.Binding) -> some View { self }

    /// Modifies this view by binding the focus state of the search field: it is not told of it.
    nonisolated public func searchFocused<V>(_ binding: FocusState<V>.Binding, equals value: V) -> some View where V: Hashable { self }
}

// MARK: - Sheets

/// The kinds of interaction available to views behind a presentation.
@available(OpenSwiftUI_v4_4, *)
public struct PresentationBackgroundInteraction: Sendable {
    enum Kind: Equatable { case automatic, enabled(PresentationDetent?), disabled }
    var kind: Kind

    public static var automatic: PresentationBackgroundInteraction { .init(kind: .automatic) }
    public static var enabled: PresentationBackgroundInteraction { .init(kind: .enabled(nil)) }
    public static func enabled(upThrough detent: PresentationDetent) -> PresentationBackgroundInteraction { .init(kind: .enabled(detent)) }
    public static var disabled: PresentationBackgroundInteraction { .init(kind: .disabled) }
}

@available(OpenSwiftUI_v4_4, *)
extension View {
    /// Controls whether people can interact with the view behind a presentation.
    nonisolated public func presentationBackgroundInteraction(_ interaction: PresentationBackgroundInteraction) -> some View {
        modifier(SheetSetting { $0.interaction = interaction })
    }

    /// Inserts an inspector at the applied position in the view hierarchy: on an iPhone, a sheet (its documentation).
    nonisolated public func inspector<V>(isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> V) -> some View where V: View {
        // Half as tall as it can be, over a page that is not dimmed and can be used (the oracle, motu's recording of its
        // Groups app, run 51686305829).
        sheet(isPresented: isPresented) {
            content().modifier(SheetSetting {
                if $0.detents.isEmpty { $0.detents = [.medium, .large] }
                if $0.dragIndicator == nil { $0.dragIndicator = .visible }
                if $0.interaction == nil { $0.interaction = .enabled(upThrough: .medium) }
            })
        }
    }

    /// Configures the icon used by dialogs within this view. An iPhone's alert has none.
    nonisolated public func dialogIcon(_ icon: Image?) -> some View { self }

    /// Enables user suppression of dialogs and alerts presented within this view. An iPhone's alert has no such toggle.
    nonisolated public func dialogSuppressionToggle(isSuppressed: Binding<Bool>) -> some View { self }

    /// Enables user suppression of dialogs and alerts presented within this view.
    nonisolated public func dialogSuppressionToggle(_ label: Text, isSuppressed: Binding<Bool>) -> some View { self }
}

// MARK: - The pointer

/// The current hovering state and value of the pointer.
@available(OpenSwiftUI_v4_0, *)
@frozen
public enum HoverPhase: Equatable, Sendable {
    case active(CGPoint)
    case ended
}

@available(OpenSwiftUI_v4_0, *)
extension View {
    /// Adds an action to perform when the pointer enters, moves within, and exits the view's bounds. An iPhone has no pointer.
    nonisolated public func onContinuousHover(coordinateSpace: some CoordinateSpaceProtocol = .local, perform action: @escaping (HoverPhase) -> Void) -> some View { self }

    /// Mark the receiver as their content might be invalidated. (Widgets.)
    nonisolated public func invalidatableContent(_ invalidatable: Bool = true) -> some View { self }
}

// MARK: - Scrolling

/// A type that describes the state of a scroll gesture of a scrollable view.
@available(OpenSwiftUI_v6_0, *)
@frozen
public enum ScrollPhase: Hashable, Sendable {
    case idle, tracking, interacting, decelerating, animating

    /// Whether the scroll view is actively scrolling.
    public var isScrolling: Bool { self != .idle }
}

/// A type that provides you with more content when the phase of a scroll view changes.
@available(OpenSwiftUI_v6_0, *)
public struct ScrollPhaseChangeContext {
    /// The geometry of the scroll view at the time of the scroll phase change.
    public let geometry: ScrollGeometry

    /// The velocity of the scroll view at the time of the scroll phase change.
    public var velocity: CGVector? { nil }
}

@available(*, unavailable)
extension ScrollPhaseChangeContext: Sendable {}

/// What the nearest scroll view under a modifier says of itself.
struct ScrollState: Equatable, Sendable {
    var geometry: ScrollGeometry
    var phase: ScrollPhase
}

struct ScrollStateKey: PreferenceKey {
    static var defaultValue: ScrollState? { nil }
    static func reduce(value: inout ScrollState?, nextValue: () -> ScrollState?) { value = value ?? nextValue() }
}

@available(OpenSwiftUI_v6_0, *)
extension View {
    /// Adds an action to be performed when a value, created from a scroll geometry, changes.
    nonisolated public func onScrollGeometryChange<T>(
        for type: T.Type,
        of transform: @escaping (ScrollGeometry) -> T,
        action: @escaping (_ oldValue: T, _ newValue: T) -> Void
    ) -> some View where T: Equatable {
        modifier(ScrollStateReader(of: { transform($0.geometry) }, action: { old, new, _ in action(old, new) }))
    }

    /// Adds an action to perform when the scroll phase of the first scroll view in the hierarchy changes.
    nonisolated public func onScrollPhaseChange(_ action: @escaping (_ oldPhase: ScrollPhase, _ newPhase: ScrollPhase) -> Void) -> some View {
        modifier(ScrollStateReader(of: \.phase, action: { old, new, _ in if old != new { action(old, new) } }))
    }

    /// Adds an action to perform when the scroll phase of the first scroll view in the hierarchy changes.
    nonisolated public func onScrollPhaseChange(_ action: @escaping (_ oldPhase: ScrollPhase, _ newPhase: ScrollPhase, _ context: ScrollPhaseChangeContext) -> Void) -> some View {
        modifier(ScrollStateReader(of: \.phase, action: { old, new, state in
            if old != new { action(old, new, ScrollPhaseChangeContext(geometry: state.geometry)) }
        }))
    }
}

private struct ScrollStateReader<T: Equatable>: ViewModifier {
    let of: (ScrollState) -> T
    let action: (T, T, ScrollState) -> Void

    @State private var last: T?

    func body(content: Content) -> some View {
        content.onPreferenceChange(ScrollStateKey.self) { state in
            guard let state else { return }
            let value = of(state), before = last ?? value
            guard last != value else { return }
            last = value
            action(before, value, state)
        }
    }
}

/// The phases that a view transitions between when it scrolls among other views.
@available(OpenSwiftUI_v5_0, *)
@frozen
public enum ScrollTransitionPhase: Hashable, Sendable {
    case topLeading, identity, bottomTrailing

    /// A Boolean that indicates whether the scroll effect should not be applied.
    public var isIdentity: Bool { self == .identity }

    /// A phase-derived value that can be used to scale or otherwise modify effects.
    public var value: Double { self == .topLeading ? -1 : self == .identity ? 0 : 1 }
}

/// The configuration of a scroll transition that controls how a transition is applied as a view is scrolled.
@available(OpenSwiftUI_v5_0, *)
public struct ScrollTransitionConfiguration {
    /// Describes a specific point in the progression of a target view within a container.
    public struct Threshold {
        public static let visible = Threshold(), hidden = Threshold(), centered = Threshold()
        public static func visible(_ amount: Double) -> Threshold { Threshold() }
        public func interpolated(towards other: Threshold, amount: Double) -> Threshold { self }
        public func inset(by distance: Double) -> Threshold { self }
    }

    public static func animated(_ animation: Animation = .default) -> ScrollTransitionConfiguration { .init() }
    public static let animated = ScrollTransitionConfiguration()
    public static func interactive(timingCurve: UnitCurve = .easeInOut) -> ScrollTransitionConfiguration { .init() }
    public static let interactive = ScrollTransitionConfiguration()
    public static let identity = ScrollTransitionConfiguration()
    public func animation(_ animation: Animation) -> ScrollTransitionConfiguration { self }
    public func threshold(_ threshold: Threshold) -> ScrollTransitionConfiguration { self }
}

@available(*, unavailable)
extension ScrollTransitionConfiguration: Sendable {}

@available(*, unavailable)
extension ScrollTransitionConfiguration.Threshold: Sendable {}

@available(OpenSwiftUI_v5_0, *)
extension View {
    /// Applies the given transition as this view appears and disappears within a container scroll view: always as a
    /// view that is wholly in sight (`identity`); NOT DONE at the edges.
    nonisolated public func scrollTransition(
        _ configuration: ScrollTransitionConfiguration = .interactive,
        axis: Axis? = nil,
        transition: @escaping @Sendable (EmptyVisualEffect, ScrollTransitionPhase) -> some VisualEffect
    ) -> some View {
        visualEffect { effect, _ in transition(effect, .identity) }
    }

    /// Applies the given transition as this view appears and disappears within a container scroll view.
    nonisolated public func scrollTransition(
        topLeading: ScrollTransitionConfiguration,
        bottomTrailing: ScrollTransitionConfiguration,
        axis: Axis? = nil,
        transition: @escaping @Sendable (EmptyVisualEffect, ScrollTransitionPhase) -> some VisualEffect
    ) -> some View {
        scrollTransition(.interactive, axis: axis, transition: transition)
    }
}

// MARK: - Storage

@available(OpenSwiftUI_v2_0, *)
extension View {
    /// The default store used by `AppStorage` contained within the view. NOT DONE: an `AppStorage` that names no store
    /// reads the standard one.
    nonisolated public func defaultAppStorage(_ store: UserDefaults) -> some View { self }
}

/// A property wrapper type that reads and writes to persisted, per-scene storage. A scene here is never restored: the
/// values live as long as the process, in a store of their own.
@available(OpenSwiftUI_v2_0, *)
@propertyWrapper
public struct SceneStorage<Value>: DynamicProperty {
    private var kept: AppStorage<Value>

    nonisolated(unsafe) private static var store: UserDefaults { SceneStore.shared }

    /// The underlying value referenced by the state variable.
    public var wrappedValue: Value {
        get { kept.wrappedValue }
        nonmutating set { kept.wrappedValue = newValue }
    }

    /// A binding to the state value.
    public var projectedValue: Binding<Value> { kept.projectedValue }

    public init(wrappedValue: Value, _ key: String) where Value == Bool { kept = AppStorage(wrappedValue: wrappedValue, key, store: Self.store) }
    public init(wrappedValue: Value, _ key: String) where Value == Int { kept = AppStorage(wrappedValue: wrappedValue, key, store: Self.store) }
    public init(wrappedValue: Value, _ key: String) where Value == Double { kept = AppStorage(wrappedValue: wrappedValue, key, store: Self.store) }
    public init(wrappedValue: Value, _ key: String) where Value == String { kept = AppStorage(wrappedValue: wrappedValue, key, store: Self.store) }
    public init(wrappedValue: Value, _ key: String) where Value == URL { kept = AppStorage(wrappedValue: wrappedValue, key, store: Self.store) }
    public init(wrappedValue: Value, _ key: String) where Value == Date { kept = AppStorage(wrappedValue: wrappedValue, key, store: Self.store) }
    public init(wrappedValue: Value, _ key: String) where Value == Data { kept = AppStorage(wrappedValue: wrappedValue, key, store: Self.store) }
    public init(wrappedValue: Value, _ key: String) where Value: RawRepresentable, Value.RawValue == Int { kept = AppStorage(wrappedValue: wrappedValue, key, store: Self.store) }
    public init(wrappedValue: Value, _ key: String) where Value: RawRepresentable, Value.RawValue == String { kept = AppStorage(wrappedValue: wrappedValue, key, store: Self.store) }
    public init(_ key: String) where Value == Bool? { kept = AppStorage(key, store: Self.store) }
    public init(_ key: String) where Value == Int? { kept = AppStorage(key, store: Self.store) }
    public init(_ key: String) where Value == Double? { kept = AppStorage(key, store: Self.store) }
    public init(_ key: String) where Value == String? { kept = AppStorage(key, store: Self.store) }
    public init(_ key: String) where Value == URL? { kept = AppStorage(key, store: Self.store) }
    public init(_ key: String) where Value == Date? { kept = AppStorage(key, store: Self.store) }
    public init(_ key: String) where Value == Data? { kept = AppStorage(key, store: Self.store) }
    public init<R>(_ key: String) where Value == R?, R: RawRepresentable, R.RawValue == String { kept = AppStorage(key, store: Self.store) }
    public init<R>(_ key: String) where Value == R?, R: RawRepresentable, R.RawValue == Int { kept = AppStorage(key, store: Self.store) }
}

@available(*, unavailable)
extension SceneStorage: Sendable {}

private enum SceneStore {
    nonisolated(unsafe) static let shared: UserDefaults = {
        let name = "dev.openswiftui.scene"
        let store = UserDefaults(suiteName: name) ?? .standard
        store.removePersistentDomain(forName: name)
        return store
    }()
}

// MARK: - Focused objects

/// A property wrapper type for an observable object supplied by the focused view or one of its ancestors: none is, as
/// an iPhone's app has no menus that would ask.
@available(OpenSwiftUI_v4_0, *)
@frozen
@propertyWrapper
@preconcurrency
@MainActor
public struct FocusedObject<ObjectType>: DynamicProperty where ObjectType: ObservableObject {
    public var wrappedValue: ObjectType? { nil }
    public init() {}
}

@available(OpenSwiftUI_v4_0, *)
extension View {
    /// Creates a new view that exposes the provided object to other views whose state depends on the focused view hierarchy.
    nonisolated public func focusedObject<T>(_ object: T?) -> some View where T: ObservableObject { self }

    /// Creates a new view that exposes the provided object to other views whose state depends on the active scene.
    nonisolated public func focusedSceneObject<T>(_ object: T?) -> some View where T: ObservableObject { self }
}
