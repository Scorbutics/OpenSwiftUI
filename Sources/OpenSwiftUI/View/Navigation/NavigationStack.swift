//
//  NavigationStack.swift
//  OpenSwiftUI
//
//  Status: WIP. The root of a stack at rest, laid out as iPhone's navigation controller lays it out
//  in its window (motu oracle): the bar under the window's status bar, with the title the root asks
//  for (large, or inline), and the root centred in what the bar and the window's safe area leave.
//  Pushing, the path, toolbars and collapsing titles are not implemented.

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

    @State
    private var title: NavigationTitleStorage?

    @State
    private var toolbar: ToolbarStorage?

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
        GeometryReader { proxy in
            NavigationStackLayout(
                root: root,
                title: title,
                items: NavigationBarItems(toolbar),
                frame: proxy.frame(in: .global),
                safeArea: proxy.safeAreaInsets
            )
        }
        .ignoresSafeArea()
        .onPreferenceChange(NavigationTitleKey.self) { title = $0 }
        .onPreferenceChange(ToolbarKey.self) { toolbar = $0 }
        // A container: what it shows is read together, its content before its bar (the order of
        // the navigation controller's views).
        .accessibilityElement(children: .contain)
    }
}

@available(*, unavailable)
extension NavigationStack: Sendable {}

/// The stack laid out in its window: where the bar is, and what it leaves the root.
private struct NavigationStackLayout<Root: View>: View {
    var root: Root
    var title: NavigationTitleStorage?
    var items: NavigationBarItems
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
        let isLarge = titleText != nil && title?.titleMode.map { $0.role != .inline } ?? true
        // The bar begins where the status bar ends (the oracle: at 56.33 in the window, whether the
        // stack fills the screen or begins lower on it), or at the stack's top below it.
        let barTop = max(0, window.statusBarHeight - frame.minY)
        let barHeight = NavigationBar.barHeight + (isLarge ? NavigationBar.largeTitleHeight : 0)
        let hasBar = titleText != nil || !items.isEmpty
        let top = hasBar ? barTop + barHeight : max(0, window.safeArea.top - frame.minY)
        let bottom = max(0, frame.maxY - (window.size.height - window.safeArea.bottom))
        ZStack(alignment: .top) {
            root
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(EdgeInsets(top: top, leading: 0, bottom: bottom, trailing: 0))
                .accessibilityElement(children: .contain)
            if hasBar {
                NavigationBar(title: titleText, isLarge: isLarge, items: items)
                    .padding(.top, barTop)
                    .accessibilityElement(children: .contain)
            }
        }
        .frame(width: frame.width, height: frame.height, alignment: .top)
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

    static let barHeight: CGFloat = 44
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
                    .font(.largeTitle.bold())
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
            if !items.leading.isEmpty || !items.trailing.isEmpty {
                HStack(spacing: 0) {
                    row(items.leading)
                    Spacer(minLength: 0)
                    row(items.trailing)
                }
                .padding(.horizontal, Self.margin)
                .frame(height: Self.barHeight)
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
