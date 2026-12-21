//
//  NavigationStack.swift
//  OpenSwiftUI
//
//  Status: WIP. The root of a stack at rest, laid out as iPhone's navigation controller lays it out
//  in its window (motu oracle): the bar under the window's status bar, with the title the root asks
//  for (large, or inline), and the root centred in what the bar and the window's safe area leave.
//  A link pushes its destination (each level under its own bar, a pushed one's led by a back
//  button); dismissing a pushed view pops it. A push slides in from the trailing edge (a
//  spring not yet measured against the oracle). The path and collapsing titles are not implemented.

public import Foundation
@_spi(Headless) public import OpenSwiftUICore

// MARK: - NavigationPath

/// A list of the values pushed on a stack. WIP: always empty, as nothing is pushed yet.
@available(OpenSwiftUI_v4_0, *)
public struct NavigationPath: Equatable {
    public init() {}

    public var count: Int { 0 }

    public var isEmpty: Bool { true }
}

// MARK: - NavigationStack

@available(OpenSwiftUI_v4_0, *)
public struct NavigationStack<Data, Root>: View where Root: View {
    var root: Root

    /// What links pushed on the root, bottom first.
    @State
    private var pushed: [NavigationPushed] = []

    /// Each level's title, by depth: what the level above shows on its back button.
    @State
    private var titles: [Int: Text] = [:]

    public init(@ViewBuilder root: () -> Root) where Data == NavigationPath {
        self.root = root()
    }

    /// Creates a navigation stack that manages its presented views with a binding to a navigation
    /// path (WIP: the path is not pushed yet; the stack shows its root).
    public init(path: Binding<NavigationPath>, @ViewBuilder root: () -> Root) where Data == NavigationPath {
        self.root = root()
    }

    /// Creates a navigation stack with homogeneous navigation state that you can control (WIP: the
    /// data is not pushed yet; the stack shows its root).
    public init(path: Binding<Data>, @ViewBuilder root: () -> Root)
        where Data: MutableCollection, Data: RandomAccessCollection, Data: RangeReplaceableCollection, Data.Element: Hashable {
        self.root = root()
    }

    public var body: some View {
        let stack = $pushed
        // Every level stays in the graph (its state kept, as the navigation controller keeps the
        // views under the top one); only the top one is seen, touched and read.
        ZStack {
            NavigationLevel(content: root, depth: 0, isTop: pushed.isEmpty, isShown: pushed.count <= 1, back: nil)
            ForEach(pushed) { entry in
                let depth = (pushed.firstIndex { $0.id == entry.id } ?? 0) + 1
                NavigationLevel(
                    content: entry.view,
                    depth: depth,
                    isTop: depth == pushed.count,
                    isShown: depth >= pushed.count - 1,
                    back: NavigationBack(title: titles[depth - 1]) {
                        NavigationPushed.pop(entry.id, from: stack)
                    }
                )
                // A pushed view covers the one under it, as a view controller's view does, and slides
                // in over it from the trailing edge; popped, it slides back out.
                .background(.background)
                .transition(.move(edge: .trailing))
            }
        }
        .onPreferenceChange(NavigationLevelTitlesKey.self) { titles = $0 }
        .transformPreference(NavigationLevelTitlesKey.self) { $0 = [:] }
        .environment(\.navigationPush, NavigationPushAction(
            push: { view, animated, onPop in NavigationPushed.push(view, on: stack, animated: animated, onPop: onPop) },
            pop: { id in NavigationPushed.pop(id, from: stack) }
        ))
        // A container: what it shows is read together, its content before its bar (the order of
        // the navigation controller's views).
        .accessibilityElement(children: .contain)
    }
}

/// A view a link pushed, and who it is while it is on the stack.
struct NavigationPushed: Identifiable {
    var id: Int
    var view: AnyView

    @MainActor
    private static var nextID = 0

    /// How a push and a pop slide: the pushed level, and the one under it, which it covers. The
    /// oracle's navigation controller moves both on one critically damped spring: its animations'
    /// stiffness 1000 and mass 3 (a response of 2π·√(3/1000) = 0.344 s), and the levels' positions
    /// sampled each frame fit that spring within 0.6 % (motu's NavigationMotionProbe, capture
    /// 50736231446: response 0.341 to 0.340, damping 1.000, push and pop alike).
    static let slide = Animation.spring(response: 2 * .pi * (3.0 / 1000).squareRoot(), dampingFraction: 1)

    /// What to call when each pushed view is popped (a bound link's `isActive` set back to false).
    @MainActor
    private static var onPop: [Int: @MainActor () -> Void] = [:]

    @MainActor
    @discardableResult
    static func push(
        _ view: AnyView,
        on stack: Binding<[NavigationPushed]>,
        animated: Bool = true,
        onPop popped: (@MainActor () -> Void)? = nil
    ) -> Int {
        nextID += 1
        let id = nextID
        withAnimation(animated ? slide : nil) { stack.wrappedValue.append(NavigationPushed(id: id, view: view)) }
        _HeadlessNavigation.pops.append((id, { pop(id, from: stack) }))
        onPop[id] = popped
        return id
    }

    /// Pops `id` and what was pushed over it.
    @MainActor
    static func pop(_ id: Int, from stack: Binding<[NavigationPushed]>) {
        guard let index = stack.wrappedValue.firstIndex(where: { $0.id == id }) else { return }
        let gone = stack.wrappedValue[index...].map(\.id)
        withAnimation(slide) { stack.wrappedValue.removeSubrange(index...) }
        _HeadlessNavigation.pops.removeAll { gone.contains($0.id) }
        for id in gone.reversed() { onPop.removeValue(forKey: id)?() }
    }
}

/// How a link pushes its destination on the stack it is in.
struct NavigationPushAction {
    /// Pushes a view (sliding it in, or not) and returns its id; the closure is called when it is popped.
    var push: @MainActor (AnyView, _ animated: Bool, _ onPop: (@MainActor () -> Void)?) -> Int
    /// Pops a pushed view by its id, and what was pushed over it.
    var pop: @MainActor (Int) -> Void

    init(
        push: @escaping @MainActor (AnyView, Bool, (@MainActor () -> Void)?) -> Int,
        pop: @escaping @MainActor (Int) -> Void
    ) {
        self.push = push
        self.pop = pop
    }
}

private struct NavigationPushKey: EnvironmentKey {
    static var defaultValue: NavigationPushAction? { nil }
}

extension EnvironmentValues {
    /// The enclosing stack's push, nil outside a stack.
    var navigationPush: NavigationPushAction? {
        get { self[NavigationPushKey.self] }
        set { self[NavigationPushKey.self] = newValue }
    }
}

/// The back button of a level pushed on another: the title of the level under it, and the pop.
struct NavigationBack {
    var title: Text?
    var action: @MainActor () -> Void
}

/// Each level's title, by its depth in the stack.
private struct NavigationLevelTitlesKey: PreferenceKey {
    static var defaultValue: [Int: Text] { [:] }

    static func reduce(value: inout [Int: Text], nextValue: () -> [Int: Text]) {
        value.merge(nextValue()) { $1 }
    }
}

/// Going back from outside the views, as the system's back gesture (an edge swipe) does: the last
/// view pushed, on any stack, is popped.
@_spi(Headless)
@MainActor
public enum _HeadlessNavigation {
    static var pops: [(id: Int, pop: @MainActor () -> Void)] = []

    /// Pops the view pushed last; false when no view is pushed.
    @discardableResult
    public static func back() -> Bool {
        guard let last = pops.last else { return false }
        last.pop()
        return true
    }

    /// Forgets every push (a new app).
    public static func reset() {
        pops = []
    }
}

/// One level of a stack: its content laid out under its own bar (its title, toolbar and bar
/// visibility, which do not reach the levels under or over it).
private struct NavigationLevel<Content: View>: View {
    var content: Content
    var depth: Int
    var isTop: Bool
    /// Drawn: the top level, and the one under it, which the top one slides over.
    var isShown: Bool
    var back: NavigationBack?

    @State
    private var title: NavigationTitleStorage?

    @State
    private var toolbar: ToolbarStorage?

    @State
    private var barAppearance: [ToolbarPlacement.Role: ToolbarAppearanceConfiguration] = [:]

    @State
    private var search: NavigationSearchField?

    @State
    private var isBackHidden = false

    var body: some View {
        GeometryReader { proxy in
            NavigationStackLayout(
                root: content.transformEnvironment(\.self) { environment in
                    // A pushed view is presented: dismissing it pops it.
                    guard let back else { return }
                    let pop = back.action
                    environment.dismiss = DismissAction { MainActor.assumeIsolated { pop() } }
                    environment.isPresented = true
                    environment.presentationMode = Binding(
                        get: { PresentationMode(isPresented: true) },
                        set: { mode in if !mode.isPresented { MainActor.assumeIsolated { pop() } } }
                    )
                },
                title: title,
                items: NavigationBarItems(toolbar),
                back: isBackHidden ? nil : back,
                isBarHidden: barAppearance[.navigationBar]?.visibility == .hidden,
                search: search.flatMap { $0.isInDrawer ? $0 : nil },
                frame: proxy.frame(in: .global),
                safeArea: proxy.safeAreaInsets
            )
        }
        .ignoresSafeArea()
        .onPreferenceChange(NavigationTitleKey.self) { title = $0 }
        .onPreferenceChange(ToolbarKey.self) { toolbar = $0 }
        .onPreferenceChange(NavigationBarAppearanceKey.self) { barAppearance = $0 }
        .onPreferenceChange(NavigationSearchKey.self) { search = $0 }
        .onPreferenceChange(NavigationBackButtonHiddenKey.self) { isBackHidden = $0 }
        // What the level asked of its bar stays with it.
        .transformPreference(NavigationTitleKey.self) { $0 = nil }
        .transformPreference(ToolbarKey.self) { $0 = ToolbarKey.defaultValue }
        .transformPreference(NavigationBarAppearanceKey.self) { $0 = NavigationBarAppearanceKey.defaultValue }
        .transformPreference(NavigationSearchKey.self) { $0 = NavigationSearchKey.defaultValue }
        .transformPreference(NavigationBackButtonHiddenKey.self) { $0 = false }
        .preference(key: NavigationLevelTitlesKey.self, value: title?.title.map { [depth: $0] } ?? [:])
        // Covered, a level moves toward the leading edge by 30 % of its width, as the oracle's does
        // (NavigationMotionProbe, capture 50736231446: the root's marker moves 121 points on a
        // 402-point screen, on the pushed level's spring), and back once it is uncovered.
        .modifier(NavigationCoveredShift(amount: isTop ? 0 : 1))
        .opacity(isShown ? 1 : 0)
        .allowsHitTesting(isTop)
        .accessibilityHidden(!isTop)
    }
}

/// Whether a pushed view hides its back button (`navigationBarBackButtonHidden(_:)`).
struct NavigationBackButtonHiddenKey: PreferenceKey {
    static var defaultValue: Bool { false }

    static func reduce(value: inout Bool, nextValue: () -> Bool) {
        value = value || nextValue()
    }
}

@available(*, unavailable)
extension NavigationStack: Sendable {}

/// The stack laid out in its window: where the bar is, and what it leaves the root.
private struct NavigationStackLayout<Root: View>: View {
    var root: Root
    var title: NavigationTitleStorage?
    var items: NavigationBarItems
    /// The back button of a pushed level.
    var back: NavigationBack?
    /// Whether the navigation bar is hidden (`toolbar(.hidden, for: .navigationBar)`: the oracle,
    /// capture 50331892333, lays the root out as with no bar, and draws no title).
    var isBarHidden: Bool
    /// The search field in the bar's drawer.
    var search: NavigationSearchField?
    /// The stack's frame in the window.
    var frame: CGRect
    /// The safe area the stack was given, for a window the renderer does not describe.
    var safeArea: EdgeInsets

    @Environment(\._headlessWindow)
    private var window

    var body: some View {
        let window = window ?? _HeadlessWindow(
            size: CGSize(width: frame.maxX, height: frame.maxY + safeArea.bottom),
            safeArea: EdgeInsets(top: frame.minY + safeArea.top, leading: 0, bottom: safeArea.bottom, trailing: 0),
            statusBarHeight: frame.minY + safeArea.top
        )
        let titleText = title?.title
        // A title, or a principal item in its place, keeps the large title's band (the oracle,
        // capture 50331892333: ToolbarItemPlacement.principal with no title, a 96-point bar).
        let isLarge = (titleText != nil || !items.principal.isEmpty)
            && title?.titleMode.map { $0.role != .inline } ?? true
        // The bar begins where the status bar ends (the oracle: at 56.33 in the window, whether the
        // stack fills the screen or begins lower on it), or at the stack's top below it.
        let barTop = max(0, window.statusBarHeight - frame.minY)
        let barHeight = NavigationBar.barHeight + (isLarge ? NavigationBar.largeTitleHeight : 0)
            + (search != nil ? NavigationBar.drawerHeight : 0)
        let hasBar = !isBarHidden && (titleText != nil || !items.isEmpty || search != nil || back != nil)
        let hasBottomBar = !items.bottom.isEmpty
        let top = hasBar ? barTop + barHeight : max(0, window.safeArea.top - frame.minY)
        let safeBottom = max(0, frame.maxY - (window.size.height - window.safeArea.bottom))
        let bottom = safeBottom + (hasBottomBar ? BottomBar.height : 0)
        ZStack(alignment: .top) {
            root
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(EdgeInsets(top: top, leading: 0, bottom: bottom, trailing: 0))
                .accessibilityElement(children: .contain)
            if hasBar {
                NavigationBar(title: titleText, isLarge: isLarge, items: items, back: back, search: search)
                    .padding(.top, barTop)
                    .accessibilityElement(children: .contain)
            }
            if hasBottomBar {
                BottomBar(items: items.bottom)
                    .padding(.bottom, safeBottom)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .accessibilityElement(children: .contain)
            }
        }
        .frame(width: frame.width, height: frame.height, alignment: .top)
    }
}

// MARK: - NavigationBackButton

/// The back button a pushed level's bar leads with: a chevron, then the title of the level under it,
/// or "Back" when it has none, in the accent colour (WIP: placed as the bar's leading items are, not
/// yet measured against the oracle).
private struct NavigationBackButton: View {
    var back: NavigationBack

    var body: some View {
        Button(action: { back.action() }) {
            HStack(spacing: 3) {
                Image(systemName: "chevron.backward").fontWeight(.semibold)
                    .accessibilityHidden(true)  // the oracle reads a back button by its title
                (back.title ?? Text("Back")).lineLimit(1)
            }
        }
        .padding(.leading, -8)
    }
}

// MARK: - NavigationBar

/// The bar at rest, as the scroll edge draws it: no background; its items in its 44 points, the
/// leading ones 16 from the leading edge, the trailing ones 16 from the trailing edge, in the middle
/// of the bar's height (the oracle); the title. Large, the title is below the 44 points, 16 from the
/// leading edge; inline, it is in the middle of the bar.
private struct NavigationBar: View {
    var title: Text?
    var isLarge: Bool
    var items: NavigationBarItems
    var back: NavigationBack?
    var search: NavigationSearchField?

    static let barHeight: CGFloat = 44
    /// The drawer under the bar that holds a search field (the oracle, capture 50331892333:
    /// SearchFieldPlacement.navigationBarDrawer, a 52-point band under the 44).
    static let drawerHeight: CGFloat = 52
    static let largeTitleHeight: CGFloat = 52
    /// The large title's top in its 52 points (the oracle: its label at 3).
    static let largeTitleTop: CGFloat = 3
    /// How far the bar's items are from its edges.
    static let margin: CGFloat = 16

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear.frame(height: Self.barHeight + (isLarge ? Self.largeTitleHeight : 0))
            if let title, isLarge {
                title
                    .font(.largeTitle.weight(.bold))
                    .lineLimit(1)
                    .padding(.leading, Self.margin)
                    .padding(.top, Self.barHeight + Self.largeTitleTop)
                    .accessibilityAddTraits(.isHeader)
            } else if let title {
                title
                    .font(.headline)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
                    .frame(height: Self.barHeight)
                    .accessibilityAddTraits(.isHeader)
            }
            if !items.principal.isEmpty {
                row(items.principal)
                    .frame(maxWidth: .infinity)
                    .frame(height: Self.barHeight)
            }
            if !items.leading.isEmpty || !items.trailing.isEmpty || back != nil {
                HStack(spacing: 0) {
                    if let back {
                        NavigationBackButton(back: back)
                    }
                    row(items.leading)
                    Spacer(minLength: 0)
                    row(items.trailing)
                }
                .padding(.horizontal, Self.margin)
                .frame(height: Self.barHeight)
            }
            if let search {
                NavigationSearchFieldView(field: search)
                    .padding(.horizontal, Self.margin)
                    .padding(.top, Self.barHeight + (isLarge ? Self.largeTitleHeight : 0))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// How far apart a bar's items are (the oracle: ToolbarItemGroup's two texts, 8 apart).
    static let itemSpacing: CGFloat = 8

    private func row(_ items: [NavigationBarItems.Item]) -> some View {
        HStack(spacing: Self.itemSpacing) {
            ForEach(items.indices, id: \.self) { index in
                if items[index].isEmphasized {
                    items[index].view.fontWeight(.semibold)
                } else {
                    items[index].view
                }
            }
        }
    }
}

/// A search field in the bar's drawer, at rest (the oracle, capture 50331892333:
/// SearchFieldPlacement.navigationBarDrawer(displayMode:)): a 36-point field a point into the drawer,
/// on a #767680 12% fill with 10-point continuous corners; the magnifying glass 6 in, the text 31⅓
/// in (empty: its prompt, else "Search"), both in the secondary colour while empty; one search-field
/// element read by the prompt and the text ("Search, Search").
private struct NavigationSearchFieldView: View {
    var field: NavigationSearchField

    static let height: CGFloat = 36
    static let top: CGFloat = 1
    static let iconLeading: CGFloat = 6
    static var iconWidth: CGFloat { 20 + 1.0 / 3 }
    static var textLeading: CGFloat { 31 + 1.0 / 3 }

    var body: some View {
        let prompt = field.prompt ?? Text("Search")
        ZStack(alignment: .leading) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .frame(width: Self.iconWidth)
                .padding(.leading, Self.iconLeading)
                .accessibilityHidden(true)
            Group {
                if field.text.isEmpty {
                    prompt.foregroundStyle(.secondary)
                } else {
                    Text(verbatim: field.text)
                }
            }
            .lineLimit(1)
            .padding(.leading, Self.textLeading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: Self.height)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(red: 118 / 255, green: 118 / 255, blue: 128 / 255, opacity: 0.12))
        )
        .contentShape(.accessibility, Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(prompt)
        .accessibilityValue(field.text.isEmpty ? prompt : Text(verbatim: field.text))
        .accessibilityAddTraits(.isSearchField)
        .padding(.top, Self.top)
        .frame(height: NavigationBar.drawerHeight, alignment: .top)
    }
}

/// The bottom toolbar at rest (the oracle, capture 50331892333: ToolbarItemPlacement.status): 49
/// points at the stack's bottom, no background, its items in the middle of its lower 44 points.
private struct BottomBar: View {
    var items: [NavigationBarItems.Item]

    static let height: CGFloat = 49
    static let itemsHeight: CGFloat = 44

    var body: some View {
        HStack(spacing: NavigationBar.itemSpacing) {
            ForEach(items.indices, id: \.self) { items[$0].view }
        }
        .frame(maxWidth: .infinity)
        .frame(height: Self.itemsHeight)
        .padding(.top, Self.height - Self.itemsHeight)
    }
}

/// The toolbar's items a stack's bar shows, by where in the bar they go (on iPhone: the navigation
/// and cancellation items lead, the primary, confirming and destructive ones trail, a principal
/// item is in the middle; the others are in other bars).
struct NavigationBarItems {
    /// An item, and whether the bar sets it in semibold: a confirming item (the oracle, capture
    /// 50331892333: ToolbarItemPlacement.confirmationAction's "Item" 36⅓ wide, a primary action's
    /// 35⅓).
    struct Item {
        var view: ViewList.View
        var isEmphasized = false
    }

    var leading: [Item] = []
    var trailing: [Item] = []
    var principal: [Item] = []

    /// The bottom toolbar's items (a status item).
    var bottom: [Item] = []

    var isEmpty: Bool { leading.isEmpty && trailing.isEmpty && principal.isEmpty }

    init(_ storage: ToolbarStorage?) {
        for entry in storage?.entries ?? [] {
            let items: [ToolbarStorage.Item] = switch entry.kind {
            case let .item(item): [item]
            case let .group(group): group.items
            default: []
            }
            for item in items where !item.isHidden {
                switch item.placement {
                case .navigation, .cancellationAction, .navigationBarLeading, ._navigationBarLeading,
                     .defaultNavigationBarLeading, ._implicitNavigation:
                    leading.append(Item(view: item.view))
                case .confirmationAction:
                    trailing.append(Item(view: item.view, isEmphasized: true))
                case .automatic, .primaryAction, .destructiveAction,
                     .navigationBarTrailing, ._navigationBarTrailing:
                    trailing.append(Item(view: item.view))
                case .principal:
                    principal.append(Item(view: item.view))
                case .status:
                    bottom.append(Item(view: item.view))
                default:
                    break
                }
            }
        }
    }
}

/// A toolbar is the same toolbar while it has the same entries: what a stack's bar keeps.
extension ToolbarStorage: Equatable {
    static func == (lhs: ToolbarStorage, rhs: ToolbarStorage) -> Bool {
        lhs.identifier == rhs.identifier && lhs.entries.map(\.id) == rhs.entries.map(\.id)
    }
}

// MARK: - navigationTitle

@available(OpenSwiftUI_v1_0, *)
extension View {
    /// Configures the view's title for purposes of navigation.
    nonisolated public func navigationTitle(_ title: Text) -> some View {
        transformPreference(NavigationTitleKey.self) { value in
            var storage = NavigationTitleStorage(title: title)
            storage.reduce(onto: value)
            value = storage
        }
    }

    /// Configures the view's title for purposes of navigation, using a localized string.
    nonisolated public func navigationTitle(_ titleKey: LocalizedStringKey) -> some View {
        navigationTitle(Text(titleKey))
    }

    /// Configures the view's title for purposes of navigation, using a string.
    @_disfavoredOverload
    nonisolated public func navigationTitle<S>(_ title: S) -> some View where S: StringProtocol {
        navigationTitle(Text(title))
    }
}

/// A covered level's shift toward the leading edge: `amount` 1 when covered, 0 when on top, animated
/// with the push or pop that changes it.
struct NavigationCoveredShift: GeometryEffect {
    var amount: CGFloat

    var animatableData: CGFloat {
        get { amount }
        set { amount = newValue }
    }

    nonisolated func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: -0.3 * size.width * amount, y: 0))
    }
}
