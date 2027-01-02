//
//  TabView.swift
//  OpenSwiftUI
//
//  Written from the public interface and documentation of SwiftUI (MIT).
//  Status: WIP. The tab bar's style on iOS at rest: the selected tab's content above a 49-point
//  bar of items, each its icon over its title, the selected one in the accent colour. The bar is
//  transparent at rest (nothing scrolls under it). A tab is selected by its item. Badges, the
//  sidebar and page styles are not drawn yet.
//

@_spi(Headless) public import OpenSwiftUICore

// MARK: - TabView

/// A view that switches between multiple child views using interactive user interface elements.
@available(OpenSwiftUI_v1_0, *)
public struct TabView<SelectionValue, Content>: View where SelectionValue: Hashable, Content: View {
    var selection: Binding<SelectionValue>?
    var content: Content

    /// The tab last chosen in the bar, when no binding says which is selected.
    @State
    private var chosen = 0

    /// Creates a tab view that uses a builder to create its tabs, with the selected one bound.
    public init(selection: Binding<SelectionValue>?, @ViewBuilder content: () -> Content) {
        self.selection = selection
        self.content = content()
    }

    /// Creates a tab view that uses a tab builder to create its tabs, with the selected one bound.
    @available(OpenSwiftUI_v6_0, *)
    public init<C>(
        selection: Binding<SelectionValue>,
        @TabContentBuilder<SelectionValue> content: () -> C
    ) where Content == TabContentBuilder<SelectionValue>.Content<C>, C: TabContent {
        self.selection = selection
        self.content = TabContentBuilder<SelectionValue>.Content(content: content())
    }

    public var body: some View {
        // What it is given, read before the view under it goes past it.
        GeometryReader { given in
            tabs(safeArea: given.safeAreaInsets)
        }
    }

    private func tabs(safeArea: EdgeInsets) -> some View {
        GeometryReader { proxy in
            Group(subviews: content) { subviews in
                TabViewLayout(
                    subviews: subviews,
                    selected: selectedIndex(in: subviews),
                    frame: proxy.frame(in: .global),
                    safeArea: safeArea,
                    select: { index in
                        if let selection, let value = subviews[index].containerValues.tag(for: SelectionValue.self) {
                            selection.wrappedValue = value
                        } else {
                            chosen = index
                        }
                    }
                )
            }
        }
        .ignoresSafeArea()
        // A container: its selected content is read before its bar (the tab bar controller's
        // order of views).
        .accessibilityElement(children: .contain)
    }

    private func selectedIndex(in subviews: SubviewsCollection) -> Int {
        guard let selection else { return min(chosen, max(0, subviews.count - 1)) }
        let value = selection.wrappedValue
        return subviews.firstIndex { $0.containerValues.tag(for: SelectionValue.self) == value } ?? 0
    }
}

@available(*, unavailable)
extension TabView: Sendable {}

@available(OpenSwiftUI_v1_0, *)
extension TabView where SelectionValue == Int {
    /// Creates a tab view that uses a builder to create its tabs.
    nonisolated public init(@ViewBuilder content: () -> Content) {
        self.selection = nil
        self.content = content()
    }
}

@available(OpenSwiftUI_v6_0, *)
extension TabView {
    /// Creates a tab view that uses a tab builder to create its tabs.
    public init<C>(
        @TabContentBuilder<Never> content: () -> C
    ) where SelectionValue == Never, Content == TabContentBuilder<Never>.Content<C>, C: TabContent {
        self.selection = nil
        self.content = TabContentBuilder<Never>.Content(content: content())
    }
}

/// What an app that has UIKit says of every tab bar (`UITabBar.appearance().isHidden`), told by its host.
@_spi(Headless)
@MainActor
public enum _HeadlessTabBar {
    public static var isHiddenByDefault: @MainActor () -> Bool = { false }

    public struct Look {
        /// The bar's own background, in place of what is drawn while content is under it.
        public var background: Color?
        /// The colour of the tabs not selected.
        public var unselected: Color?
        /// Whether nothing is seen through it (`isTranslucent = false`): what the tabs show ends at the bar.
        public var isOpaque: Bool

        public init(background: Color? = nil, unselected: Color? = nil, isOpaque: Bool = false) {
            self.background = background
            self.isOpaque = isOpaque
            self.unselected = unselected
        }
    }

    /// The look at the scroll edge (true), or with content under the bar.
    public static var look: @MainActor (_ isAtScrollEdge: Bool) -> Look = { _ in Look() }
}

/// What the app said of every page control (`UIPageControl.appearance()`): the dots a tab view of pages has.
@_spi(Headless)
public enum _HeadlessPageControl {
    public static var look: @MainActor () -> (selected: Color?, others: Color?) = { (nil, nil) }
}

/// Whether a tab view's bar is hidden, for UIKit code in one of its tabs (`tabBarController?.tabBar.isHidden`): one bar
/// for all the tabs, so what one of them sets stays when another is shown.
@_spi(Headless)
public struct _HeadlessTabBarHold {
    let hidden: Binding<Bool>
    public var isHidden: Bool {
        get { hidden.wrappedValue }
        nonmutating set { if hidden.wrappedValue != newValue { hidden.wrappedValue = newValue } }
    }
}

private struct HeadlessTabBarHoldKey: EnvironmentKey {
    static var defaultValue: _HeadlessTabBarHold? { nil }
}

extension EnvironmentValues {
    /// In a tab of a tab view.
    @Entry var isInTab = false
}

@_spi(Headless)
extension EnvironmentValues {
    /// The bar of the tab view this is in, or nil.
    public var _headlessTabBar: _HeadlessTabBarHold? {
        get { self[HeadlessTabBarHoldKey.self] }
        set { self[HeadlessTabBarHoldKey.self] = newValue }
    }
}

/// What a container's content keeps clear of the keyboard, past the container's own bars of `bottom` points.
/// `below` is how far the container ends over the window's bottom.
struct KeyboardOverBars: ViewModifier {
    var bottom: CGFloat
    var below: CGFloat
    @Environment(\.headlessKeyboard) private var keyboard

    func body(content: Content) -> some View {
        if HeadlessKeyboard.isShown {
            content
                .environment(\.headlessKeyboard, HeadlessKeyboard(height: keyboard.height, containerBottom: bottom))
                .headlessKeyboardInset(keyboard.height - below - bottom)
        } else {
            content
        }
    }
}

// MARK: - TabViewLayout

private struct TabViewLayout: View {
    var subviews: SubviewsCollection
    var selected: Int
    var frame: CGRect
    /// The safe area the tab view was given: a bar it is under, besides the window's own.
    var safeArea: EdgeInsets
    var select: @MainActor (Int) -> Void

    /// How far a finger has moved the pages of a paged one.
    @State
    private var swipe: CGFloat = 0

    /// The tabs shown so far: each keeps its state while another is selected, as the tab bar
    /// controller keeps its view controllers.
    @State
    private var visited: Set<Int> = []

    /// The tabs whose content goes on under the bar, past where it is scrolled to, as their scroll views
    /// tell it.
    @State
    private var covered: Set<Int> = []

    @Environment(\._headlessWindow)
    private var window

    @Environment(\.tabViewIsPaged)
    private var isPaged

    @Environment(\.navigationSpan)
    private var navigationSpan

    /// Whether the list of the tabs the bar has no room for is shown, in place of the tab selected.
    @State
    private var isMoreOpen = false

    @Environment(\.horizontalSizeClass)
    private var sizeClass

    /// What each tab asks of the bar (`toolbar(_:for: .tabBar)`).
    @State
    private var asked: [Int: ToolbarAppearanceConfiguration] = [:]

    /// What UIKit code in a tab made of the bar, once it did.
    @State
    private var held: Bool?

    /// Whether the bar is hidden: by the tab shown, or by the app for every tab bar.
    private var isBarHidden: Bool {
        switch asked[selected]?.visibility ?? .automatic {
        case .hidden: true
        case .visible: false
        case .automatic: held ?? _HeadlessTabBar.isHiddenByDefault()
        }
    }

    var body: some View {
        let isBarHidden = isBarHidden
        let window = window ?? _HeadlessWindow(
            size: CGSize(width: frame.maxX, height: frame.maxY),
            safeArea: EdgeInsets(),
            statusBarHeight: 0
        )
        // The content's safe area: the window's below the status bar, as far as the view reaches
        // into it (the oracle centres a tab's text in the frame below it), and the bar's.
        // Pages in a navigation stack have only the safe area they were given. Told to ignore it, they are as large as the
        // room there is with it, and in the middle of what is left without: 33⅙ points down under an inline title, 59⅙
        // under a large one, 17 up when only the end is ignored (motu's Paged, ios-apps run 52749864338, on both Macs).
        let span = isPaged ? navigationSpan : nil
        // (Tabs with a bar keep clear of the navigation bar over them all the same: the same recording.)
        let top = span != nil ? safeArea.top
            : max(0, window.safeArea.top - frame.minY, safeArea.top, (navigationSpan?.lowerBound ?? 0) - frame.minY)
        let home = span != nil ? safeArea.bottom
            : max(0, min(window.safeArea.bottom, frame.maxY - (window.size.height - window.safeArea.bottom)))
        let shift = span.map { max(0, $0.lowerBound - frame.minY - safeArea.top) - max(0, frame.maxY - $0.upperBound - safeArea.bottom) } ?? 0
        let barHeight = isPaged || isBarHidden ? home : TabBar.height + home + (glassAccessory == nil ? 0 : Self.accessoryHeight + 8)
        let more = more
        ZStack(alignment: .bottom) {
            if isMoreOpen, !more.isEmpty {
                MoreTabs(items: more.map { TabBarItem.Content(values: subviews[$0].containerValues) }, top: window.statusBarHeight) { item in
                    isMoreOpen = false
                    if more[item] != selected { visited.insert(selected); select(more[item]) }
                }
            }
            ForEach(visited.union(shown).filter(subviews.indices.contains).sorted(), id: \.self) { index in
                let isMore = more.contains(index)
                // A stack in a page has its bar under the whole safe area, not where the status bar ends (InshortsCloneApp,
                // motu's ios-apps run 52742219291: its title 5⅓ points lower than a stack's elsewhere).
                tab(index, top: isMore ? window.statusBarHeight + MoreTabs.barHeight : top, barHeight: barHeight, below: window.size.height - frame.maxY)
                    .environment(\._headlessWindow, isMore ? window.lowered(by: MoreTabs.barHeight) : isPaged ? self.window?.lowered(by: window.safeArea.top - window.statusBarHeight) : self.window)
                    .environment(\.navigationSpan, isPaged ? nil : navigationSpan)
                    .environment(\.tabBarFollower, index == selected ? followed : nil)
                    .environment(\.tabBarTop, isPaged ? nil : frame.maxY - barHeight)
                    .offset(y: shift / 2)
                if isMore, index == selected, !isMoreOpen {
                    NavigationBackButton(back: NavigationBack(title: Text("More")) { isMoreOpen = true })
                        .padding(.top, window.statusBarHeight)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            }
            if isPaged {
                // Of a tab view that ignores the safe area, they are at its own end (memento's welcome, motu's ios-apps run
                // 52720735771: their middle 22⅓ over the screen's), where its pages still keep clear of it.
                PageIndex(count: subviews.count, selected: selected) { turn(to: $0) }
                    .padding(.bottom, min(home, safeArea.bottom))
            } else if !isBarHidden {
                // Content under the bar shows through it blurred; at the content's end, and over what
                // does not scroll, the bar has no background (motu's TabBarProbe, capture 51113133664).
                let isCovered = covered.contains(selected)
                BarFill(asked: asked[selected], isCovered: isCovered || _HeadlessLook.isGlass, look: _HeadlessTabBar.look(!isCovered).background, edge: .top)
                    // As wide as the tabs, however wide the page makes itself (PizzaDeliveryApp's rows, Outrigger's ios-apps run
                    // 53045986155).
                    .frame(width: frame.width, height: barHeight)
                if _HeadlessLook.isGlass {
                    glassBar
                        .frame(width: frame.width, height: barHeight, alignment: .bottom)
                        .accessibilityElement(children: .contain)
                } else {
                bar
                    .frame(width: frame.width)
                    .environmentScheme(BarFill.scheme(asked[selected], isCovered: isCovered))
                    .padding(.bottom, home)
                    .accessibilityElement(children: .contain)
                }
            }
        }
        .frame(width: frame.width, height: frame.height)
        // Nor is a page seen past its tabs (motu's Fourteenths, ios-apps run 53202176428: tabs padded by 40).
        .clipped()
        .modifier(TabPaging(gesture: isPaged ? paging : nil))
        .onChange(of: selected) { old, _ in
            if isPaged { visited.insert(old) }
            isMoreOpen = false
            isMinimized = false
            follower.last = nil
        }
    }

    private func tab(_ index: Int, top: CGFloat, barHeight: CGFloat, below: CGFloat) -> some View {
        subviews[index]
            .environment(\.isInTab, true)
            .onPreferenceChange(ContentUnderBottomBarKey.self) { isCovered in
                if isCovered { covered.insert(index) } else { covered.remove(index) }
            }
            .transformPreference(ContentUnderBottomBarKey.self) { $0 = false }
            .onPreferenceChange(TabBarAppearanceKey.self) { asked[index] = $0[.tabBar] }
            .transformPreference(TabBarAppearanceKey.self) { $0 = [:] }
            // A tab names no bar around the tabs, while every tab visited has its buttons there (motu's Thirteenths, run
            // 53131643053).
            .transformPreference(NavigationTitleKey.self) { $0?.title = nil }
            // A page larger than the tabs is in the middle of what the bars leave, and moves none of the others (Sismanoglou).
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
            // The keyboard goes over the bar, and the content keeps clear of it.
            .modifier(KeyboardOverBars(bottom: barHeight, below: below))
            .safeAreaInsets(EdgeInsets(top: top, leading: 0, bottom: barHeight, trailing: 0))
            .modifier(TabEnd(height: !isPaged && !isBarHidden && _HeadlessTabBar.look(true).isOpaque ? barHeight : nil))
            .environment(\._headlessTabBar, _HeadlessTabBarHold(hidden: Binding(get: { held ?? _HeadlessTabBar.isHiddenByDefault() }, set: { held = $0 })))
            .coordinateSpace(.named(TabPage.name))
            .accessibilityElement(children: .contain)
            .modifier(TabPlace(
                isSelected: index == selected && !isMoreOpen,
                // Pages are side by side.
                page: isPaged ? CGFloat(index - selected) * frame.width + swipe : nil
            ))
            .allowsHitTesting(index == selected && !isMoreOpen)
            .accessibilityHidden(index != selected || isMoreOpen)
    }

    /// The tabs that are in the bar's order and not hidden.
    private var listed: [Int] { subviews.indices.filter { !subviews[$0].containerValues.tabItem.isHidden } }

    /// The tabs an iPhone's bar has no room for: past five, all but four are in a list, behind one named "More"
    /// (motu's Rooms, run 52217632897).
    private var more: [Int] {
        let listed = listed
        return isPaged || sizeClass == .regular || listed.count <= 5 ? [] : Array(listed.dropFirst(4))
    }

    private var bar: some View {
        let more = more, inBar = listed.filter { !more.contains($0) }
        return TabBar(
            unselected: _HeadlessTabBar.look(!covered.contains(selected)).unselected,
            items: inBar.map { TabBarItem.Content(values: subviews[$0].containerValues) } + (more.isEmpty ? [] : [.more]),
            selected: isMoreOpen || more.contains(selected) ? inBar.count : inBar.firstIndex(of: selected) ?? -1,
            select: { shown in
                guard shown < inBar.count else { isMoreOpen = true; return }
                isMoreOpen = false
                visited.insert(selected)
                select(inBar[shown])
            }
        )
    }

    @Environment(\.tabBarMinimizeBehavior)
    private var minimizing

    /// Whether the page's scrolling has made the bar small, and what tells it.
    @State
    private var isMinimized = false
    @State
    private var follower = TabBarFollower()

    private var followed: TabBarFollower? {
        guard _HeadlessLook.isGlass, minimizing.kind == .onScrollDown || minimizing.kind == .onScrollUp, !isPaged else { return nil }
        let isDown = minimizing.kind == .onScrollDown
        follower.turned = { goesDown in
            let isSmall = goesDown == isDown
            if isSmall != isMinimized { withAnimation(.spring(response: 0.35, dampingFraction: 1)) { isMinimized = isSmall } }
        }
        return follower
    }

    @Environment(\.tabViewBottomAccessory)
    private var accessory

    /// The view over iOS 26's tab bar.
    private var glassAccessory: AnyView? { _HeadlessLook.isGlass ? accessory : nil }
    private static var accessoryHeight: CGFloat { 48 }

    /// iOS 26's bar: the tabs on a capsule whose top is where the bar's is, and the search's tab on a disc after it, 21 from
    /// the screen's sides together (motu's TwentySix, runs 53251533664 and 53256070733).
    private var glassBar: some View {
        let more = more, all = listed.filter { !more.contains($0) }
        let search = all.last { subviews[$0].containerValues.tabItem.isSearch }
        let inBar = all.filter { $0 != search }
        let items = inBar.map { TabBarItem.Content(values: subviews[$0].containerValues) } + (more.isEmpty ? [] : [.more])
        let shown = isMoreOpen || more.contains(selected) ? inBar.count : inBar.firstIndex(of: selected) ?? -1
        let room = min(frame.width - 2 * GlassTabs<EmptyView>.margin, 500) - (search == nil ? 0 : GlassTabs<EmptyView>.height + 8)
        func open(_ tab: Int) {
            isMoreOpen = false
            visited.insert(selected)
            select(tab)
        }
        let isSmall = isMinimized && followed != nil && items.indices.contains(shown)
        return VStack(spacing: 8) {
            if !isSmall, let glassAccessory {
                // (Its glass is there when nothing is in it: music-apple-app, ios-apps-26 run 53273717246.)
                ZStack { Color.clear; glassAccessory }
                    .environment(\.tabViewBottomAccessoryPlacement, .expanded)
                    .frame(maxWidth: .infinity)
                    .frame(height: Self.accessoryHeight)
                    .background { GlassFill(shape: Capsule(style: .continuous)) }
                    .padding(.horizontal, GlassTabs<EmptyView>.margin)
            }
            if isSmall {
                // Small: the selected tab's icon and the search's, each on a disc of 48 (TwentySix, ios-apps-26 run 53280030438), what was over the bar
                // between them.
                HStack(spacing: 8) {
                    TabBarItem(content: items[shown], isSelected: true, unselected: nil, isAlone: true, aloneHeight: 48) { withAnimation { isMinimized = false } }
                        .frame(width: 48, height: 48).background { GlassFill(shape: Circle()) }
                    if let glassAccessory {
                        ZStack { Color.clear; glassAccessory }
                            .environment(\.tabViewBottomAccessoryPlacement, .inline)
                            .frame(height: Self.accessoryHeight)
                            .background { GlassFill(shape: Capsule(style: .continuous)) }
                    } else { Spacer(minLength: 0) }
                    if let search {
                        TabBarItem(content: TabBarItem.Content(values: subviews[search].containerValues), isSelected: false, unselected: nil, isAlone: true, aloneHeight: 48) { isMinimized = false; open(search) }
                            .frame(width: 48, height: 48).background { GlassFill(shape: Circle()) }
                    }
                }
                .padding(.horizontal, 28)
                .padding(.top, 7)
                .frame(height: TabBar.height + min(home, 34), alignment: .top)
            } else {
            HStack(spacing: 0) {
                // Under a view of its own it is as wide as that; its search is at the other side (the same run).
                GlassTabs(count: items.count, selected: shown, width: room, isWide: glassAccessory != nil) { index in
                    TabBarItem(content: items[index], isSelected: index == shown, unselected: _HeadlessTabBar.look(true).unselected) {
                        if index < inBar.count { open(inBar[index]) } else { isMoreOpen = true }
                    }
                }
                if let search {
                    Spacer(minLength: 8)
                    let isOn = search == selected && !isMoreOpen
                    TabBarItem(content: TabBarItem.Content(values: subviews[search].containerValues), isSelected: isOn, unselected: nil, isAlone: true) { open(search) }
                        .frame(width: GlassTabs<EmptyView>.height, height: GlassTabs<EmptyView>.height)
                        .background { GlassFill(shape: Circle()) }
                }
            }
            .frame(maxWidth: search == nil ? nil : room + GlassTabs<EmptyView>.height + 8)
            .frame(maxWidth: .infinity)
            // Past the bar's own height, over the home indicator's room.
            .frame(height: TabBar.height + min(home, 34), alignment: .top)
            }
        }
    }

    /// What the window's own safe area keeps under the bar.
    private var home: CGFloat {
        guard let window else { return 0 }
        return max(0, min(window.safeArea.bottom, frame.maxY - (window.size.height - window.safeArea.bottom)))
    }

    /// The tab selected, and the page a finger is bringing in beside it.
    private var shown: Set<Int> {
        guard isPaged, swipe != 0 else { return [selected] }
        return [selected, swipe < 0 ? selected + 1 : selected - 1]
    }

    /// The pages follow a finger that moves across them, and rest at the one it was thrown to (WIP: the
    /// spring is not measured against the oracle).
    private var paging: some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { value in
                let x = value.translation.width
                // One that scrolls a page down or up does not turn it.
                guard swipe != 0 || abs(x) > abs(value.translation.height) else { return }
                let isPast = x > 0 ? selected == 0 : selected >= subviews.count - 1
                swipe = isPast ? x / 3 : x
            }
            .onEnded { value in
                guard swipe != 0 else { return }
                let end = value.predictedEndTranslation.width
                turn(to: selected + (end < -frame.width / 2 ? 1 : end > frame.width / 2 ? -1 : 0))
            }
    }

    private func turn(to page: Int) {
        withAnimation(.spring(response: 0.35, dampingFraction: 1)) {
            swipe = 0
            if page != selected, subviews.indices.contains(page) { select(page) }
        }
    }
}

/// A tab is shown or not; a page is where it is.
private struct TabPlace: ViewModifier {
    var isSelected: Bool
    var page: CGFloat?

    func body(content: Content) -> some View {
        if let page {
            content.offset(x: page)
        } else {
            content.opacity(isSelected ? 1 : 0)
        }
    }
}

/// The space of a tab's page, from its top.
enum TabPage {
    static let name = "_HeadlessTabPage"
}

/// What a tab shows ends at a bar nothing is seen through.
private struct TabEnd: ViewModifier {
    var height: CGFloat?

    func body(content: Content) -> some View {
        if let height {
            content.clipShape(AboveBar(height: height))
        } else {
            content
        }
    }
}

private struct AboveBar: Shape {
    var height: CGFloat

    nonisolated func path(in rect: CGRect) -> Path {
        Path(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: max(0, rect.height - height)))
    }
}

private struct TabPaging<G: Gesture>: ViewModifier {
    var gesture: G?

    func body(content: Content) -> some View {
        if let gesture {
            content.clipped().contentShape(Rectangle()).simultaneousGesture(gesture)
        } else {
            content
        }
    }
}

// MARK: - PageIndex

/// A dot for each page, the selected one bright, as UIPageControl's documentation describes it: touched
/// past its middle it turns to the next page, before it to the previous one (WIP: its sizes and colours are
/// not measured against the oracle).
private struct PageIndex: View {
    var count: Int
    var selected: Int
    var turn: @MainActor (Int) -> Void

    @Environment(\.pageIndexDisplayMode)
    private var displayMode

    @Environment(\.pageIndexBackgroundDisplayMode)
    private var background

    private static let dot: CGFloat = 8
    private static let gap: CGFloat = 9 + 2.0 / 3
    private static let margin: CGFloat = 15
    private static let height: CGFloat = 26

    /// motu's recording of github-contributions, run 51463261083: dots at 184 on 246, over white.
    private var hasBackground: Bool { background == .always }

    private var isShown: Bool {
        switch displayMode.role {
        case .automatic: count > 1
        case .always: true
        case .never: false
        }
    }

    var body: some View {
        if isShown {
            let look = _HeadlessPageControl.look()
            let width = CGFloat(count) * (Self.dot + Self.gap) - Self.gap + 2 * Self.margin
            HStack(spacing: Self.gap) {
                ForEach(0 ..< count, id: \.self) { index in
                    Circle()
                        .fill(index == selected ? look.selected ?? .white : look.others ?? (hasBackground ? Color.black.opacity(0.25) : Color.white.opacity(0.3)))
                        .frame(width: Self.dot, height: Self.dot)
                }
            }
            .frame(width: width, height: Self.height)
            .background {
                if hasBackground { Capsule().fill(Color.black.opacity(0.035)) }
            }
            .contentShape(Rectangle())
            .onTapGesture { location in turn(location.x < width / 2 ? selected - 1 : selected + 1) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Page \(selected + 1) of \(count)"))
            .accessibilityAction { turn(selected + 1) }
            .padding(.bottom, 12)
        }
    }
}

// MARK: - TabBar

/// The bar of a tab view: its items side by side, inset 2 points from its sides and 1 from its top.
private struct TabBar: View {
    var unselected: Color?
    var items: [TabBarItem.Content]
    var selected: Int
    var select: @MainActor (Int) -> Void

    static let height: CGFloat = 49

    var body: some View {
        // 4 apart (motu's recordings of three apps, run 51463261083: four at 2, 103, 203 and 304, 96.5 wide).
        HStack(spacing: 4) {
            ForEach(items.indices, id: \.self) { index in
                TabBarItem(content: items[index], isSelected: index == selected, unselected: unselected, select: { select(index) })
            }
        }
        .padding(EdgeInsets(top: 1, leading: 2, bottom: 0, trailing: 2))
        .frame(maxWidth: .infinity)
        .frame(height: Self.height, alignment: .top)
    }
}

/// The tabs a bar has no room for, each a row that goes to it: 44 points tall, its icon's middle at 25⅓, its title at 50⅔,
/// a chevron at its end, under a bar with the title "More" (motu's Rooms, run 52217632897). WIP: iOS slides to the tab.
private struct MoreTabs: View {
    var items: [TabBarItem.Content]
    /// Where the bar begins.
    var top: CGFloat
    var select: @MainActor (Int) -> Void

    static let barHeight: CGFloat = 44

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("More").font(.headline).frame(maxWidth: .infinity).frame(height: Self.barHeight).accessibilityAddTraits(.isHeader)
            line
            ForEach(items.indices, id: \.self) { index in
                Button { select(index) } label: {
                    HStack(spacing: 0) {
                        (items[index].label ?? AnyView(EmptyView())).labelStyle(MoreTabLabelStyle())
                        Spacer(minLength: 0)
                        ListDisclosure().padding(.trailing, 20)
                    }
                    .frame(height: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(items[index].values.isDisabled)
                line
            }
        }
        .padding(.top, top)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var line: some View {
        ListMetrics.separator.frame(height: 1.0 / 3).padding(.leading, 50 + 2.0 / 3).padding(.bottom, -1.0 / 3)
    }
}

private struct MoreTabLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        ZStack(alignment: .leading) {
            configuration.icon
                .symbolVariant(.fill)
                .foregroundStyle(Color.accentColor)
                .frame(width: 50 + 2.0 / 3)
                .accessibilityHidden(true)
            configuration.title.padding(.leading, 50 + 2.0 / 3)
        }
    }
}

extension _HeadlessWindow {
    /// The window as what is under a bar of that height in it sees it.
    fileprivate func lowered(by height: CGFloat) -> _HeadlessWindow {
        var window = self
        window.statusBarHeight += height
        window.safeArea.top = window.statusBarHeight
        return window
    }
}

/// One tab's item: its icon centred at the top of its cell, its title 34⅓ points down, in 10-point
/// medium; the selected one in the accent colour. The cell is one button element, named by its
/// title.
private struct TabBarItem: View {
    struct Content {
        var label: AnyView?
        var values: TabItemValues
        var badge: Text?

        init(values: ContainerValues) {
            label = values.tabItemLabel
            self.values = values.tabItem
            badge = values.tabItemBadge
        }

        /// The item that opens the list of the others.
        private init() {
            label = AnyView(Label("More", systemImage: "ellipsis"))
            values = TabItemValues()
        }

        static let more = Content()
    }

    var content: Content
    var isSelected: Bool
    var unselected: Color?
    /// Whether it is on glass of its own, its icon alone.
    var isAlone = false
    var aloneHeight = GlassTabs<EmptyView>.height
    var select: @MainActor () -> Void

    @Environment(\.tintColor)
    private var tint

    @Environment(\.colorScheme)
    private var scheme

    /// (iOS 26: 54, the icon's middle 20 under its top and the title 36⅓.)
    static var cellHeight: CGFloat { _HeadlessLook.pick(48, glass: 54) }
    static var iconTop: CGFloat { _HeadlessLook.pick(2 + 2 / 3, glass: 5 + 2.0 / 3) }
    static let iconHeight: CGFloat = 28 + 1 / 3
    static var titleTop: CGFloat { _HeadlessLook.pick(34 + 1 / 3, glass: 35) }

    var body: some View {
        let values = content.values
        ZStack(alignment: .top) {
            Rectangle().fill(Color.clear)
            if let label = content.label {
                label.input(TabItemLabelInput.self).labelStyle(TabItemLabelStyle(isAlone: isAlone))
            }
            if let badge = content.badge { GeometryReader { TabBadge(label: badge, cell: $0.size.width) } }
        }
        .frame(maxWidth: .infinity)
        .frame(height: isAlone ? aloneHeight : Self.cellHeight)
        .foregroundStyle(isSelected ? tint ?? .accentColor : unselected ?? (_HeadlessLook.isGlass ? Color.primary.opacity(0.9) : scheme == .dark ? Color(white: 117 / 255) : Color(red: 0.6, green: 0.6, blue: 0.6)))
        .contentShape(Rectangle())
        .onTapGesture { select() }
        .disabled(values.isDisabled)
        .contentShape(.accessibility, Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { if !values.isDisabled { select() } }
        .modifier(TabItemAccessibility(values: values))
    }
}

/// A tab item's badge: white on red, over its icon's end, inside its cell (motu's Presses, run 52182320451: 11⅔ from the
/// icon's middle; "1,234" ends with the cell).
private struct TabBadge: View {
    var label: Text
    var cell: CGFloat

    @State private var width: CGFloat = 18

    var body: some View {
        label
            .font(.system(size: 13))
            .foregroundStyle(.white)
            .lineLimit(1)
            .padding(.horizontal, 5)
            .frame(minWidth: 18, minHeight: 18)
            .background { Capsule().fill(Color.red) }
            .fixedSize()
            .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { width = $0 }
            .offset(x: min(cell / 2 + 11 + 2.0 / 3, cell - width), y: 2)
    }
}

/// The accessibility a tab's modifiers give its item.
private struct TabItemAccessibility: ViewModifier {
    var values: TabItemValues

    func body(content: Content) -> some View {
        var view = AnyView(content)
        if let label = values.accessibilityLabel {
            view = AnyView(view.accessibilityLabel(label))
        }
        if let hint = values.accessibilityHint {
            view = AnyView(view.accessibilityHint(hint))
        }
        if let value = values.accessibilityValue {
            view = AnyView(view.accessibilityValue(value))
        }
        if let identifier = values.accessibilityIdentifier {
            view = AnyView(view.accessibilityIdentifier(identifier))
        }
        return view
    }
}

/// A tab item's label: its icon over its title, the icon not read (the item is named by its title).
private struct TabItemLabelStyle: LabelStyle {
    var isAlone = false

    @State private var width: CGFloat = 0

    func makeBody(configuration: Configuration) -> some View {
        if isAlone {
            configuration.icon.symbolVariant(.fill).font(.system(size: 24, weight: .medium)).frame(maxWidth: .infinity, maxHeight: .infinity).accessibilityHidden(true)
                // Its title is said, not shown.
                .overlay { configuration.title.opacity(0) }
        } else {
        ZStack(alignment: .top) {
            configuration.icon
                // iOS fills a tab bar's symbols (SymbolVariants' documentation).
                .symbolVariant(.fill)
                .font(.system(size: 24))
                .frame(height: TabBarItem.iconHeight)
                .padding(.top, TabBarItem.iconTop)
                .accessibilityHidden(true)
            configuration.title
                .font(.system(size: 10, weight: .medium))
                .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { width = $0 }
                .preference(key: GlassTabTitleKey.self, value: _HeadlessLook.isGlass ? width : 0)
                .padding(.top, TabBarItem.titleTop)
        }
        }
    }
}

// MARK: - Container values

/// What a tab's modifiers say of its item in the bar.
struct TabItemValues {
    var isDisabled = false
    var isHidden = false
    /// Whether the tab is the search's.
    var isSearch = false
    var accessibilityLabel: Text?
    var accessibilityHint: Text?
    var accessibilityValue: Text?
    var accessibilityIdentifier: String?
    var menu: AnyView?
}

private struct TabItemLabelKey: ContainerValueKey {
    static var defaultValue: AnyView? { nil }
}

private struct TabItemDisabledKey: ContainerValueKey { static var defaultValue: Bool { false } }
private struct TabItemSearchKey: ContainerValueKey { static var defaultValue: Bool { false } }
private struct TabItemHiddenKey: ContainerValueKey { static var defaultValue: Bool { false } }
private struct TabItemAccessibilityLabelKey: ContainerValueKey { static var defaultValue: Text? { nil } }
private struct TabItemAccessibilityHintKey: ContainerValueKey { static var defaultValue: Text? { nil } }
private struct TabItemAccessibilityValueKey: ContainerValueKey { static var defaultValue: Text? { nil } }
private struct TabItemAccessibilityIdentifierKey: ContainerValueKey { static var defaultValue: String? { nil } }
private struct TabItemMenuKey: ContainerValueKey { static var defaultValue: AnyView? { nil } }

extension ContainerValues {
    /// The label of the tab a view is the content of.
    var tabItemLabel: AnyView? {
        get { self[TabItemLabelKey.self] }
        set { self[TabItemLabelKey.self] = newValue }
    }

    /// What the tab's modifiers say of its item, each in a value of its own (a modifier writes its
    /// own and leaves the others).
    var tabItem: TabItemValues {
        get {
            TabItemValues(
                isDisabled: self[TabItemDisabledKey.self],
                isHidden: self[TabItemHiddenKey.self],
                isSearch: self[TabItemSearchKey.self],
                accessibilityLabel: self[TabItemAccessibilityLabelKey.self],
                accessibilityHint: self[TabItemAccessibilityHintKey.self],
                accessibilityValue: self[TabItemAccessibilityValueKey.self],
                accessibilityIdentifier: self[TabItemAccessibilityIdentifierKey.self],
                menu: self[TabItemMenuKey.self]
            )
        }
        set {
            self[TabItemDisabledKey.self] = newValue.isDisabled
            self[TabItemHiddenKey.self] = newValue.isHidden
            self[TabItemSearchKey.self] = newValue.isSearch
            self[TabItemAccessibilityLabelKey.self] = newValue.accessibilityLabel
            self[TabItemAccessibilityHintKey.self] = newValue.accessibilityHint
            self[TabItemAccessibilityValueKey.self] = newValue.accessibilityValue
            self[TabItemAccessibilityIdentifierKey.self] = newValue.accessibilityIdentifier
            self[TabItemMenuKey.self] = newValue.menu
        }
    }
}

// MARK: - TabItemParts

/// What a tab item shows of the views it is given: the first image and the first text, whatever they
/// are arranged in ("a tab view only supports tab items of type Label, Text, and Image", tabItem's
/// documentation). A `Label` is drawn as it is.
enum TabItemParts {
    static func label<V: View>(of view: V) -> AnyView {
        var parts = (icon: Image?.none, title: Text?.none)
        guard !collect(view, into: &parts, depth: 0), parts.icon != nil || parts.title != nil else { return AnyView(view) }
        return AnyView(Label { parts.title } icon: { parts.icon })
    }

    /// Reads a view's value, not the graph: true when it holds a `Label`.
    private static func collect(_ value: Any, into parts: inout (icon: Image?, title: Text?), depth: Int) -> Bool {
        if let image = value as? Image { parts.icon = parts.icon ?? image; return false }
        if let text = value as? Text { parts.title = parts.title ?? text; return false }
        let name = String(describing: type(of: value))
        if name.hasPrefix("Label<") || name == "DefaultTabLabel" { return true }
        guard depth < 24 else { return false }
        // An app's own view is what its body is; the framework's containers hold their views.
        if let view = value as? any View, let body = body(of: view) { return collect(body, into: &parts, depth: depth + 1) }
        for child in Mirror(reflecting: value).children where collect(child.value, into: &parts, depth: depth + 1) { return true }
        return false
    }

    private static func body<V: View>(of view: V) -> Any? {
        guard V.Body.self != Never.self, !String(reflecting: V.self).hasPrefix("OpenSwiftUI") else { return nil }
        return MainActor.assumeIsolated { view.body }
    }
}

// MARK: - View + tabItem

@available(OpenSwiftUI_v1_0, *)
extension View {
    /// Sets the tab bar item associated with this view.
    nonisolated public func tabItem<V>(@ViewBuilder _ label: () -> V) -> some View where V: View {
        containerValue(\.tabItemLabel, TabItemParts.label(of: label()))
    }
}

// MARK: - TabContent

/// A type that provides content for programmatically selectable tabs in a tab view.
@available(OpenSwiftUI_v6_0, *)
@MainActor
@preconcurrency
public protocol TabContent<TabValue> {
    /// The type of value that represents this tab's selection.
    associatedtype TabValue: Hashable where TabValue == Body.TabValue

    associatedtype _IdentifiedView: View = _TabContentBodyAdaptor<Self>

    /// The views the content stands for, each tab's content with its label as a container value.
    var _identifiedView: _IdentifiedView { get }

    /// The type of content representing the body of this tab content.
    associatedtype Body: TabContent

    /// The contents of the tab.
    @TabContentBuilder<TabValue>
    var body: Body { get }
}

@available(OpenSwiftUI_v6_0, *)
extension TabContent where _IdentifiedView == _TabContentBodyAdaptor<Self> {
    public var _identifiedView: _TabContentBodyAdaptor<Self> {
        _TabContentBodyAdaptor(content: self)
    }
}

/// The views of a tab content's body.
@available(OpenSwiftUI_v6_0, *)
public struct _TabContentBodyAdaptor<C>: View where C: TabContent {
    var content: C

    public var body: C.Body._IdentifiedView {
        content.body._identifiedView
    }
}

@available(*, unavailable)
extension _TabContentBodyAdaptor: Sendable {}

// MARK: - Tab

/// The content for a tab and the tab's associated tab item in a tab view.
@available(OpenSwiftUI_v6_0, *)
public struct Tab<Value, Content, Label> {
    var value: Value?
    var content: Content
    var label: Label
    var isSearch = false
}

@available(*, unavailable)
extension Tab: Sendable {}

/// A tab's label from its title and image: the title with the image as its icon.
@available(OpenSwiftUI_v6_0, *)
public struct DefaultTabLabel: View {
    var label: OpenSwiftUI.Label<Text, Image>

    public var body: some View {
        label
    }
}

@available(*, unavailable)
extension DefaultTabLabel: Sendable {}

@available(OpenSwiftUI_v6_0, *)
extension Tab: TabContent where Value: Hashable, Content: View, Label: View {
    public typealias TabValue = Value

    public var _identifiedView: some View {
        TabIdentifiedView(value: value, content: content, label: label, isSearch: isSearch)
    }

    public var body: Tab<Value, Content, Label> { return self }

    nonisolated public init<S>(
        _ title: S, systemImage: String, value: Value, @ViewBuilder content: () -> Content
    ) where Label == DefaultTabLabel, S: StringProtocol {
        self.init(value: value, content: content(), label: DefaultTabLabel(label: .init(title, systemImage: systemImage)))
    }

    nonisolated public init(
        _ titleKey: LocalizedStringKey, systemImage: String, value: Value, @ViewBuilder content: () -> Content
    ) where Label == DefaultTabLabel {
        self.init(value: value, content: content(), label: DefaultTabLabel(label: .init(titleKey, systemImage: systemImage)))
    }

    nonisolated public init<S>(
        _ title: S, image: String, value: Value, @ViewBuilder content: () -> Content
    ) where Label == DefaultTabLabel, S: StringProtocol {
        self.init(value: value, content: content(), label: DefaultTabLabel(label: .init(title, image: image)))
    }

    nonisolated public init(
        _ titleKey: LocalizedStringKey, image: String, value: Value, @ViewBuilder content: () -> Content
    ) where Label == DefaultTabLabel {
        self.init(value: value, content: content(), label: DefaultTabLabel(label: .init(titleKey, image: image)))
    }

    nonisolated public init(value: Value, @ViewBuilder content: () -> Content) where Label == EmptyView {
        self.init(value: value, content: content(), label: EmptyView())
    }

    nonisolated public init(value: Value, @ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) {
        self.init(value: value, content: content(), label: label())
    }

    nonisolated public init<V>(
        value: V, @ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label
    ) where Value == V?, V: Hashable {
        self.init(value: .some(value), content: content(), label: label())
    }
}

@available(OpenSwiftUI_v6_0, *)
extension Tab where Value == Never, Content: View, Label: View {
    @_disfavoredOverload
    public init<S>(_ title: S, systemImage: String, role: TabRole?, @ViewBuilder content: () -> Content) where Label == DefaultTabLabel, S: StringProtocol {
        self.init(title, systemImage: systemImage, content: content)
        isSearch = role == .search
    }

    public init(_ titleKey: LocalizedStringKey, systemImage: String, role: TabRole?, @ViewBuilder content: () -> Content) where Label == DefaultTabLabel {
        self.init(titleKey, systemImage: systemImage, content: content)
        isSearch = role == .search
    }

    @_disfavoredOverload
    public init<S>(_ title: S, image: String, role: TabRole?, @ViewBuilder content: () -> Content) where Label == DefaultTabLabel, S: StringProtocol {
        self.init(title, image: image, content: content)
        isSearch = role == .search
    }

    public init(_ titleKey: LocalizedStringKey, image: String, role: TabRole?, @ViewBuilder content: () -> Content) where Label == DefaultTabLabel {
        self.init(titleKey, image: image, content: content)
        isSearch = role == .search
    }

    public init(role: TabRole?, @ViewBuilder content: () -> Content) where Label == DefaultTabLabel {
        self.init("Search", systemImage: "magnifyingglass", content: content)
        isSearch = role == .search
    }

    public init(role: TabRole?, @ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) {
        self.init(content: content, label: label)
        isSearch = role == .search
    }

    @_disfavoredOverload
    public init<S>(_ title: S, systemImage: String, @ViewBuilder content: () -> Content) where Label == DefaultTabLabel, S: StringProtocol {
        self.init(value: nil, content: content(), label: DefaultTabLabel(label: .init(title, systemImage: systemImage)))
    }

    public init(_ titleKey: LocalizedStringKey, systemImage: String, @ViewBuilder content: () -> Content) where Label == DefaultTabLabel {
        self.init(value: nil, content: content(), label: DefaultTabLabel(label: .init(titleKey, systemImage: systemImage)))
    }

    @_disfavoredOverload
    public init<S>(_ title: S, image: String, @ViewBuilder content: () -> Content) where Label == DefaultTabLabel, S: StringProtocol {
        self.init(value: nil, content: content(), label: DefaultTabLabel(label: .init(title, image: image)))
    }

    public init(_ titleKey: LocalizedStringKey, image: String, @ViewBuilder content: () -> Content) where Label == DefaultTabLabel {
        self.init(value: nil, content: content(), label: DefaultTabLabel(label: .init(titleKey, image: image)))
    }

    public init(@ViewBuilder content: () -> Content) where Label == EmptyView {
        self.init(value: nil, content: content(), label: EmptyView())
    }

    public init(@ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) {
        self.init(value: nil, content: content(), label: label())
    }
}

// MARK: - TabRole

/// A value that defines the purpose of the tab.
@available(OpenSwiftUI_v6_0, *)
public struct TabRole: Hashable, Sendable {
    private enum Role { case search }
    private var role: Role

    /// The search role. Off UIKit its tab is in the bar where it is written, as any other.
    public static var search: TabRole { TabRole(role: .search) }
}

@available(OpenSwiftUI_v6_0, *)
extension Tab where Value: Hashable, Content: View, Label: View {
    @_disfavoredOverload
    nonisolated public init<S>(
        _ title: S, image: String, value: Value, role: TabRole?, @ViewBuilder content: () -> Content
    ) where Label == DefaultTabLabel, S: StringProtocol {
        self.init(title, image: image, value: value, content: content)
        isSearch = role == .search
    }

    nonisolated public init(
        _ titleKey: LocalizedStringKey, image: String, value: Value, role: TabRole?, @ViewBuilder content: () -> Content
    ) where Label == DefaultTabLabel {
        self.init(titleKey, image: image, value: value, content: content)
        isSearch = role == .search
    }

    @_disfavoredOverload
    nonisolated public init<S>(
        _ title: S, systemImage: String, value: Value, role: TabRole?, @ViewBuilder content: () -> Content
    ) where Label == DefaultTabLabel, S: StringProtocol {
        self.init(title, systemImage: systemImage, value: value, content: content)
        isSearch = role == .search
    }

    nonisolated public init(
        _ titleKey: LocalizedStringKey, systemImage: String, value: Value, role: TabRole?, @ViewBuilder content: () -> Content
    ) where Label == DefaultTabLabel {
        self.init(titleKey, systemImage: systemImage, value: value, content: content)
        isSearch = role == .search
    }

    /// A tab with a role and no label is named for its role.
    nonisolated public init(value: Value, role: TabRole?, @ViewBuilder content: () -> Content) where Label == DefaultTabLabel {
        self.init("Search", systemImage: "magnifyingglass", value: value, content: content)
        isSearch = role == .search
    }

    nonisolated public init(
        value: Value, role: TabRole?, @ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label
    ) {
        self.init(value: value, content: content, label: label)
        isSearch = role == .search
    }
}

/// A tab's content, tagged with its value, with its label for the bar.
private struct TabIdentifiedView<Value, Content, Label>: View where Value: Hashable, Content: View, Label: View {
    var value: Value?
    var content: Content
    var label: Label
    var isSearch = false

    var body: some View {
        if let value {
            content.tag(value).containerValue(\.tabItemLabel, TabItemParts.label(of: label)).containerValue(\.tabItem.isSearch, isSearch)
        } else {
            content.containerValue(\.tabItemLabel, TabItemParts.label(of: label)).containerValue(\.tabItem.isSearch, isSearch)
        }
    }
}

// MARK: - Never + TabContent

@available(OpenSwiftUI_v6_0, *)
extension Never: TabContent {
    public typealias TabValue = Never
    public var _identifiedView: Never { switch self {} }
}

// MARK: - Optional + TabContent

@available(OpenSwiftUI_v6_0, *)
extension Optional: TabContent where Wrapped: TabContent {
    public typealias TabValue = Wrapped.TabValue

    public var _identifiedView: Wrapped._IdentifiedView? {
        map { $0._identifiedView }
    }

    public var body: Optional<Wrapped> { return self }
}

// MARK: - Tabs from other content

/// A type-erased tab content.
@available(OpenSwiftUI_v6_0, *)
public struct AnyTabContent<SelectionValue>: TabContent where SelectionValue: Hashable {
    public typealias TabValue = SelectionValue

    public let _identifiedView: AnyView

    public init<T>(_ tabContent: T) where SelectionValue == T.TabValue, T: TabContent {
        _identifiedView = AnyView(tabContent._identifiedView)
    }

    public var body: AnyTabContent<SelectionValue> { return self }
}

@available(*, unavailable)
extension AnyTabContent: Sendable {}

@available(OpenSwiftUI_v6_0, *)
extension _ConditionalContent: TabContent where TrueContent: TabContent, FalseContent: TabContent, TrueContent.TabValue == FalseContent.TabValue {
    public typealias TabValue = TrueContent.TabValue

    public var _identifiedView: _ConditionalContent<TrueContent._IdentifiedView, FalseContent._IdentifiedView> {
        switch storage {
        case let .trueContent(content): .init(__storage: .trueContent(content._identifiedView))
        case let .falseContent(content): .init(__storage: .falseContent(content._identifiedView))
        }
    }

    public var body: _ConditionalContent<TrueContent, FalseContent> { return self }
}

/// A group of tabs is its tabs to the builder, not a tab content itself: `Group.Body` is `Never`, which is a tab content
/// too, and the compiler does not choose between that and the group's own.
@available(OpenSwiftUI_v6_0, *)
extension Group where Content: TabContent {
    public init<V>(@TabContentBuilder<V> content: () -> Content) where V == Content.TabValue {
        self.init(_content: content())
    }
}

@available(OpenSwiftUI_v6_0, *)
extension ForEach: TabContent where Content: TabContent {
    public typealias TabValue = Content.TabValue

    nonisolated public init<V>(
        _ data: Data, id: KeyPath<Data.Element, ID>, @TabContentBuilder<V> content: @escaping (Data.Element) -> Content
    ) where V == Content.TabValue {
        self.init(data, idGenerator: .keyPath(id), content: content)
    }

    public var _identifiedView: ForEach<Data, ID, Content._IdentifiedView> {
        ForEach<Data, ID, Content._IdentifiedView>(self) { $0._identifiedView }
    }

    public var body: ForEach<Data, ID, Content> { return self }
}

@available(OpenSwiftUI_v6_0, *)
extension ForEach where ID == Data.Element.ID, Content: TabContent, Data.Element: Identifiable {
    public init<V>(_ data: Data, @TabContentBuilder<V> content: @escaping (Data.Element) -> Content) where V == Content.TabValue {
        self.init(data, idGenerator: .keyPath(\.id), content: content)
    }
}

@available(OpenSwiftUI_v6_0, *)
extension ForEach where Data == Range<Int>, ID == Int, Content: TabContent {
    @_semantics("swiftui.requires_constant_range")
    public init<V>(_ data: Range<Int>, @TabContentBuilder<V> content: @escaping (Int) -> Content) where V == Content.TabValue {
        self.init(data, idGenerator: .offset, content: content)
    }
}

// MARK: - TabContentBuilder

/// A result builder that constructs tabs for a tab view.
@available(OpenSwiftUI_v6_0, *)
@resultBuilder
public struct TabContentBuilder<TabValue> where TabValue: Hashable {
    /// The views of a tab view's tabs.
    public struct Content<C>: View where C: TabContent {
        var content: C

        public var body: some View {
            content._identifiedView
        }
    }

    public static func buildExpression(_ content: some TabContent<TabValue>) -> some TabContent<TabValue> {
        content
    }

    public static func buildExpression<C>(_ group: Group<C>) -> C where C: TabContent, C.TabValue == TabValue {
        group.content
    }

    public static func buildBlock(_ content: some TabContent<TabValue>) -> some TabContent<TabValue> {
        content
    }

    public static func buildIf(_ content: (some TabContent<TabValue>)?) -> (some TabContent<TabValue>)? {
        content
    }

    public static func buildEither<T, F>(first: T) -> _ConditionalContent<T, F>
    where T: TabContent, F: TabContent, TabValue == T.TabValue, T.TabValue == F.TabValue {
        .init(__storage: .trueContent(first))
    }

    public static func buildEither<T, F>(second: F) -> _ConditionalContent<T, F>
    where T: TabContent, F: TabContent, TabValue == T.TabValue, T.TabValue == F.TabValue {
        .init(__storage: .falseContent(second))
    }

    public static func buildLimitedAvailability<T>(_ content: T) -> AnyTabContent<T.TabValue> where T: TabContent {
        AnyTabContent(content)
    }
}

@available(*, unavailable)
extension TabContentBuilder: Sendable {}

@available(*, unavailable)
extension TabContentBuilder.Content: Sendable {}

@available(OpenSwiftUI_v6_0, *)
extension TabContentBuilder {
    public static func buildBlock<C0, C1>(_ c0: C0, _ c1: C1) -> some TabContent<TabValue> where TabValue == C0.TabValue, C0: TabContent, C1: TabContent, C0.TabValue == C1.TabValue {
        _TupleTabContent<TabValue, (C0._IdentifiedView, C1._IdentifiedView)>((c0._identifiedView, c1._identifiedView))
    }

    public static func buildBlock<C0, C1, C2>(_ c0: C0, _ c1: C1, _ c2: C2) -> some TabContent<TabValue> where TabValue == C0.TabValue, C0: TabContent, C1: TabContent, C2: TabContent, C0.TabValue == C1.TabValue, C1.TabValue == C2.TabValue {
        _TupleTabContent<TabValue, (C0._IdentifiedView, C1._IdentifiedView, C2._IdentifiedView)>((c0._identifiedView, c1._identifiedView, c2._identifiedView))
    }

    public static func buildBlock<C0, C1, C2, C3>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3) -> some TabContent<TabValue> where TabValue == C0.TabValue, C0: TabContent, C1: TabContent, C2: TabContent, C3: TabContent, C0.TabValue == C1.TabValue, C1.TabValue == C2.TabValue, C2.TabValue == C3.TabValue {
        _TupleTabContent<TabValue, (C0._IdentifiedView, C1._IdentifiedView, C2._IdentifiedView, C3._IdentifiedView)>((c0._identifiedView, c1._identifiedView, c2._identifiedView, c3._identifiedView))
    }

    public static func buildBlock<C0, C1, C2, C3, C4>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4) -> some TabContent<TabValue> where TabValue == C0.TabValue, C0: TabContent, C1: TabContent, C2: TabContent, C3: TabContent, C4: TabContent, C0.TabValue == C1.TabValue, C1.TabValue == C2.TabValue, C2.TabValue == C3.TabValue, C3.TabValue == C4.TabValue {
        _TupleTabContent<TabValue, (C0._IdentifiedView, C1._IdentifiedView, C2._IdentifiedView, C3._IdentifiedView, C4._IdentifiedView)>((c0._identifiedView, c1._identifiedView, c2._identifiedView, c3._identifiedView, c4._identifiedView))
    }

    public static func buildBlock<C0, C1, C2, C3, C4, C5>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5) -> some TabContent<TabValue> where TabValue == C0.TabValue, C0: TabContent, C1: TabContent, C2: TabContent, C3: TabContent, C4: TabContent, C5: TabContent, C0.TabValue == C1.TabValue, C1.TabValue == C2.TabValue, C2.TabValue == C3.TabValue, C3.TabValue == C4.TabValue, C4.TabValue == C5.TabValue {
        _TupleTabContent<TabValue, (C0._IdentifiedView, C1._IdentifiedView, C2._IdentifiedView, C3._IdentifiedView, C4._IdentifiedView, C5._IdentifiedView)>((c0._identifiedView, c1._identifiedView, c2._identifiedView, c3._identifiedView, c4._identifiedView, c5._identifiedView))
    }

    public static func buildBlock<C0, C1, C2, C3, C4, C5, C6>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6) -> some TabContent<TabValue> where TabValue == C0.TabValue, C0: TabContent, C1: TabContent, C2: TabContent, C3: TabContent, C4: TabContent, C5: TabContent, C6: TabContent, C0.TabValue == C1.TabValue, C1.TabValue == C2.TabValue, C2.TabValue == C3.TabValue, C3.TabValue == C4.TabValue, C4.TabValue == C5.TabValue, C5.TabValue == C6.TabValue {
        _TupleTabContent<TabValue, (C0._IdentifiedView, C1._IdentifiedView, C2._IdentifiedView, C3._IdentifiedView, C4._IdentifiedView, C5._IdentifiedView, C6._IdentifiedView)>((c0._identifiedView, c1._identifiedView, c2._identifiedView, c3._identifiedView, c4._identifiedView, c5._identifiedView, c6._identifiedView))
    }

    public static func buildBlock<C0, C1, C2, C3, C4, C5, C6, C7>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7) -> some TabContent<TabValue> where TabValue == C0.TabValue, C0: TabContent, C1: TabContent, C2: TabContent, C3: TabContent, C4: TabContent, C5: TabContent, C6: TabContent, C7: TabContent, C0.TabValue == C1.TabValue, C1.TabValue == C2.TabValue, C2.TabValue == C3.TabValue, C3.TabValue == C4.TabValue, C4.TabValue == C5.TabValue, C5.TabValue == C6.TabValue, C6.TabValue == C7.TabValue {
        _TupleTabContent<TabValue, (C0._IdentifiedView, C1._IdentifiedView, C2._IdentifiedView, C3._IdentifiedView, C4._IdentifiedView, C5._IdentifiedView, C6._IdentifiedView, C7._IdentifiedView)>((c0._identifiedView, c1._identifiedView, c2._identifiedView, c3._identifiedView, c4._identifiedView, c5._identifiedView, c6._identifiedView, c7._identifiedView))
    }

    public static func buildBlock<C0, C1, C2, C3, C4, C5, C6, C7, C8>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8) -> some TabContent<TabValue> where TabValue == C0.TabValue, C0: TabContent, C1: TabContent, C2: TabContent, C3: TabContent, C4: TabContent, C5: TabContent, C6: TabContent, C7: TabContent, C8: TabContent, C0.TabValue == C1.TabValue, C1.TabValue == C2.TabValue, C2.TabValue == C3.TabValue, C3.TabValue == C4.TabValue, C4.TabValue == C5.TabValue, C5.TabValue == C6.TabValue, C6.TabValue == C7.TabValue, C7.TabValue == C8.TabValue {
        _TupleTabContent<TabValue, (C0._IdentifiedView, C1._IdentifiedView, C2._IdentifiedView, C3._IdentifiedView, C4._IdentifiedView, C5._IdentifiedView, C6._IdentifiedView, C7._IdentifiedView, C8._IdentifiedView)>((c0._identifiedView, c1._identifiedView, c2._identifiedView, c3._identifiedView, c4._identifiedView, c5._identifiedView, c6._identifiedView, c7._identifiedView, c8._identifiedView))
    }

    public static func buildBlock<C0, C1, C2, C3, C4, C5, C6, C7, C8, C9>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8, _ c9: C9) -> some TabContent<TabValue> where TabValue == C0.TabValue, C0: TabContent, C1: TabContent, C2: TabContent, C3: TabContent, C4: TabContent, C5: TabContent, C6: TabContent, C7: TabContent, C8: TabContent, C9: TabContent, C0.TabValue == C1.TabValue, C1.TabValue == C2.TabValue, C2.TabValue == C3.TabValue, C3.TabValue == C4.TabValue, C4.TabValue == C5.TabValue, C5.TabValue == C6.TabValue, C6.TabValue == C7.TabValue, C7.TabValue == C8.TabValue, C8.TabValue == C9.TabValue {
        _TupleTabContent<TabValue, (C0._IdentifiedView, C1._IdentifiedView, C2._IdentifiedView, C3._IdentifiedView, C4._IdentifiedView, C5._IdentifiedView, C6._IdentifiedView, C7._IdentifiedView, C8._IdentifiedView, C9._IdentifiedView)>((c0._identifiedView, c1._identifiedView, c2._identifiedView, c3._identifiedView, c4._identifiedView, c5._identifiedView, c6._identifiedView, c7._identifiedView, c8._identifiedView, c9._identifiedView))
    }
}

/// Several tabs, their views side by side.
@available(OpenSwiftUI_v6_0, *)
public struct _TupleTabContent<T, U>: TabContent where T: Hashable {
    public typealias TabValue = T

    public let _identifiedView: TupleView<U>

    public init(_ content: U) {
        _identifiedView = TupleView(content)
    }

    public var body: _TupleTabContent<T, U> { return self }
}

// MARK: - TabContent modifiers

/// A tab whose item in the bar is changed: a container value written on its views.
@available(OpenSwiftUI_v6_0, *)
struct ModifiedTabContent<Base>: TabContent where Base: TabContent {
    typealias TabValue = Base.TabValue

    var base: Base
    var write: (AnyView) -> AnyView

    var _identifiedView: some View {
        write(AnyView(base._identifiedView))
    }

    var body: ModifiedTabContent<Base> { return self }
}

@available(OpenSwiftUI_v6_0, *)
extension TabContent {
    private func writing<V>(
        _ keyPath: WritableKeyPath<ContainerValues, V>,
        _ value: V,
        if isEnabled: Bool = true
    ) -> ModifiedTabContent<Self> {
        ModifiedTabContent(base: self) { view in
            isEnabled ? AnyView(view.containerValue(keyPath, value)) : view
        }
    }

    /// Adds a condition that controls whether users can select this tab.
    nonisolated public func disabled(_ disabled: Bool) -> some TabContent<Self.TabValue> {
        writing(\.tabItem.isDisabled, disabled)
    }

    /// Adds a label to the tab's item that describes it for accessibility.
    nonisolated public func accessibilityLabel(_ label: Text, isEnabled: Bool = true) -> some TabContent<Self.TabValue> {
        writing(\.tabItem.accessibilityLabel, label, if: isEnabled)
    }

    nonisolated public func accessibilityLabel(_ labelKey: LocalizedStringKey, isEnabled: Bool = true) -> some TabContent<Self.TabValue> {
        accessibilityLabel(Text(labelKey), isEnabled: isEnabled)
    }

    @_disfavoredOverload
    nonisolated public func accessibilityLabel<S>(_ label: S, isEnabled: Bool = true) -> some TabContent<Self.TabValue> where S: StringProtocol {
        accessibilityLabel(Text(label), isEnabled: isEnabled)
    }

    /// Communicates to the user what happens after selecting the tab.
    nonisolated public func accessibilityHint(_ hint: Text, isEnabled: Bool = true) -> some TabContent<Self.TabValue> {
        writing(\.tabItem.accessibilityHint, hint, if: isEnabled)
    }

    nonisolated public func accessibilityHint(_ hintKey: LocalizedStringKey, isEnabled: Bool = true) -> some TabContent<Self.TabValue> {
        accessibilityHint(Text(hintKey), isEnabled: isEnabled)
    }

    @_disfavoredOverload
    nonisolated public func accessibilityHint<S>(_ hint: S, isEnabled: Bool = true) -> some TabContent<Self.TabValue> where S: StringProtocol {
        accessibilityHint(Text(hint), isEnabled: isEnabled)
    }

    /// Adds a textual description of the value that the tab's item contains.
    nonisolated public func accessibilityValue(_ valueDescription: Text, isEnabled: Bool = true) -> some TabContent<Self.TabValue> {
        writing(\.tabItem.accessibilityValue, valueDescription, if: isEnabled)
    }

    nonisolated public func accessibilityValue(_ valueKey: LocalizedStringKey, isEnabled: Bool = true) -> some TabContent<Self.TabValue> {
        accessibilityValue(Text(valueKey), isEnabled: isEnabled)
    }

    @_disfavoredOverload
    nonisolated public func accessibilityValue<S>(_ value: S, isEnabled: Bool = true) -> some TabContent<Self.TabValue> where S: StringProtocol {
        accessibilityValue(Text(value), isEnabled: isEnabled)
    }

    /// Uses the string you specify to identify the tab's item.
    nonisolated public func accessibilityIdentifier(_ identifier: String, isEnabled: Bool = true) -> some TabContent<Self.TabValue> {
        writing(\.tabItem.accessibilityIdentifier, identifier, if: isEnabled)
    }

    /// Adds a context menu to the tab's item (shown on a long press; nothing at rest).
    nonisolated public func contextMenu<M>(@ViewBuilder menuItems: () -> M) -> some TabContent<Self.TabValue> where M: View {
        writing(\.tabItem.menu, AnyView(menuItems()))
    }

    /// Generates a badge for the tab from an integer value: none for zero.
    nonisolated public func badge(_ count: Int) -> some TabContent<Self.TabValue> {
        writing(\.tabItemBadge, count == 0 ? nil : Text(count, format: .number))
    }

    /// Generates a badge for the tab from a text view: none for nil.
    nonisolated public func badge(_ label: Text?) -> some TabContent<Self.TabValue> {
        writing(\.tabItemBadge, label)
    }

    nonisolated public func badge(_ key: LocalizedStringKey) -> some TabContent<Self.TabValue> {
        badge(Text(key))
    }

    @_disfavoredOverload
    nonisolated public func badge<S>(_ label: S) -> some TabContent<Self.TabValue> where S: StringProtocol {
        badge(Text(label))
    }

    /// Hides the tab and its item.
    nonisolated public func hidden(_ hidden: Bool = true) -> some TabContent<Self.TabValue> {
        writing(\.tabItem.isHidden, hidden)
    }

    /// The identifier the tab is customized by.
    nonisolated public func customizationID(_ id: String) -> some TabContent<Self.TabValue> {
        ModifiedTabContent(base: self) { $0 }
    }
}
