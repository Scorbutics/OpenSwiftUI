//
//  ScrollView.swift
//  OpenSwiftUI
//
//  Status: WIP. Lays out and clips like SwiftUI's scroll view, at rest at its initial position. Off
//  UIKit a finger drags its content along its axes and a fling decelerates as UIScrollView's normal
//  rate does and bounces at the content's edges; it goes on under the bars, collapses a large title and
//  has the bars draw their background. Indicators, content insets, scroll targets are not
//  implemented, nor is a large title left half collapsed settling open or closed.

public import Foundation
@_spi(ForOpenSwiftUIOnly)
@_spi(Headless) public import OpenSwiftUICore

/// A scrollable view.
///
/// The scroll view displays its content within the scrollable content region. Content is laid out
/// with no limit along the scroll axes, and the scroll view takes the space it is offered along them;
/// across them it is as large as its content.
///
/// At rest the content is at its initial position. Off UIKit a finger drags it along the scroll axes
/// (beside the content's own gestures: a row stays tappable) and a fling decelerates.
@available(OpenSwiftUI_v1_0, *)
public struct ScrollView<Content>: View where Content: View {
    /// The scroll view's content.
    public var content: Content

    /// The scrollable axes of the scroll view.
    public var axes: Axis.Set

    /// A value that indicates whether the scroll view displays the scrollable component of the content
    /// offset, in a way that's suitable for the platform.
    public var showsIndicators: Bool

    /// Creates a new instance that's scrollable in the direction of the given axis and can show
    /// indicators while scrolling.
    public init(
        _ axes: Axis.Set = .vertical,
        showsIndicators: Bool = true,
        @ViewBuilder content: () -> Content
    ) {
        self.axes = axes
        self.showsIndicators = showsIndicators
        self.content = content()
    }

    public var body: some View {
        #if (canImport(CoreText) && canImport(Darwin))
        ScrollViewLayout(axes: axes) {
            content
        }
        .clipped()
        #else
        // A row that scrolls something of its own leads nowhere itself: the links in it have no disclosure indicator
        // (motu's recording of SwiftTemplates' Movies, run 52689017566: posters in a row, 149 apart, and no chevron).
        ScrollingContent(axes: axes, content: content.environment(\.isInListRow, false))
        #endif
    }
}

#if !(canImport(CoreText) && canImport(Darwin))
/// The content and the viewport a scroll view last laid out: how far it can scroll.
private final class ScrollExtent {
    var content: CGSize = .zero
    var viewport: CGSize = .zero
    /// How much of the viewport's height a navigation bar's large title gave up as it was scrolled away.
    var collapse: CGFloat = 0
    /// Where the content is while no finger has moved it (`defaultScrollAnchor(_:)`).
    var start: CGSize = .zero

    /// How far the content can scroll, from where it rests under the whole bar.
    var upper: CGSize {
        CGSize(
            width: max(0, content.width - viewport.width),
            height: max(0, content.height - (viewport.height - collapse))
        )
    }
}

/// Where a scroll view's viewport is: its size, and the safe area it touches at each edge.
private struct ScrollViewport: Equatable, Sendable {
    var size: CGSize = .zero
    var insets = EdgeInsets()
}

/// The edited field in a scroll view, and where both are in the window: the scroll view moves its content so that the
/// keyboard does not cover the field.
final class ScrollReveal {
    /// The rows of the list the scroll view is.
    let rows = RowGestures()
    /// Where the field is in the content.
    var field: CGRect? { didSet { if field == nil { before = nil } } }
    var viewport: CGRect = .zero
    var show: () -> Void = {}

    /// The space of the content a scroll view moves.
    static let content = "_HeadlessScrolledContent"

    /// Where the content was before it went to show the field: nil when it did not, or was moved since.
    var before: CGFloat?
    /// When it went there. Until it has arrived, what is said of the field is on its way.
    private var went = Date.distantPast
    func goes(from offset: CGFloat) { before = offset; went = Date() }

    /// A field begins to be edited, or is where it was not.
    func has(_ field: CGRect, isNew: Bool) {
        if isNew { before = nil } else if Date().timeIntervalSince(went) < 0.3 { return }
        self.field = field
    }

    /// How much further than `offset` the content has to go for the field to be seen, `collapse` of the viewport being the
    /// title's that was scrolled away: nothing when it is. It stops where the field's end is the keyboard's top (motu's
    /// recording of its own questions, run 51548095438: a field at 504, 34 tall, and a form's at 516, 22 tall, over a keyboard
    /// at 538; Elevenths, run 53055075686).
    func distance(from offset: CGFloat, collapse: CGFloat) -> CGFloat {
        guard let field, viewport.height > 0 else { return 0 }
        let top = offset - collapse, bottom = top + viewport.height
        if field.maxY > bottom { return field.maxY - bottom }
        return field.minY < top ? field.minY - top : 0
    }
}

private struct ListRevealKey: EnvironmentKey {
    static var defaultValue: ScrollReveal? { nil }
}

private struct ScrollRevealKey: EnvironmentKey {
    static var defaultValue: ScrollReveal? { nil }
}

extension EnvironmentValues {
    /// The vertical scroll view around.
    var scrollReveal: ScrollReveal? {
        get { self[ScrollRevealKey.self] }
        set { self[ScrollRevealKey.self] = newValue }
    }

    /// The one a list has given its rows, for the scroll view it puts them in: a row keeps the list's environment.
    var listReveal: ScrollReveal? {
        get { self[ListRevealKey.self] }
        set { self[ListRevealKey.self] = newValue }
    }
}

/// The content, moved by the finger, as UIScrollView moves it. The offset is how far the content is
/// scrolled from its initial position (positive: towards its end). Inside its bounds it follows the
/// finger; past an edge it follows it less and less (the rubber band). Lifted inside its bounds with a
/// velocity, it travels on as UIScrollView's normal deceleration takes it (0.998 of its velocity left
/// each millisecond), and a fling that reaches an edge goes past it and bounces back; lifted past an
/// edge, it springs back to it (`ScrollMotion`).
private struct ScrollingContent<Content: View>: View {
    var axes: Axis.Set
    var content: Content

    @State private var offsetX: CGFloat = 0
    @State private var offsetY: CGFloat = 0
    /// The finger moves the sheet the view is in.
    @State private var isPullingSheet = false
    /// The finger has hold of a row of the list, not of the scroll view (RowGestures).
    @State private var isRowHeld = false
    @Environment(\.sheetPull) private var sheetPull
    /// Where a fling or a bounce shows the content now, along each axis, while one runs.
    @State private var shownX = ScrollMotion.Shown()
    @State private var shownY = ScrollMotion.Shown()
    /// The offset when the drag began.
    @State private var start: CGSize?
    @State private var extent = ScrollExtent()
    @State private var viewport = ScrollViewport()
    /// Whether it begins at the top of its tab's page, or of the window without one.
    @State private var isAtPageTop = false
    @State private var ownReveal = ScrollReveal()

    @State private var requests = ScrollHost()
    /// The views in it, for what aligns to them.
    @State private var registry = ScrollIDRegistry()

    @Environment(\.scrollPositionLink)
    private var position

    @Environment(\.scrollHost)
    private var outerScroll

    @Environment(\.listReveal)
    private var listReveal

    private var reveal: ScrollReveal { listReveal ?? ownReveal }
    /// Whether the content has left where `defaultScrollAnchor(_:)` puts it.
    @State private var isMoved = false

    @Environment(\.scrollConfiguration)
    private var configuration

    @Environment(\.self)
    private var environment

    @Environment(\.navigationBarScroll)
    private var navigationBar

    @Environment(\.navigationBarCollapse)
    private var collapse

    @Environment(\.tabBarFollower)
    private var tabBar

    /// Whether content is left past the viewport's end, under a bar there.
    @State private var isUnderBottomBar = false

    private var isVertical: Bool { axes.contains(.vertical) }

    /// How far past the viewport the content shows: under the bars it touches, and sideways as far as the safe area
    /// goes (the coffees of CaffeinePal, `safeAreaPadding(.horizontal, 16)`, motu's ios-apps run 52742219291: the next
    /// one's first 6 points show at the screen's edge).
    private var outsets: EdgeInsets {
        let isHorizontal = axes.contains(.horizontal)
        return EdgeInsets(
            top: viewport.insets.top, leading: isHorizontal ? viewport.insets.leading : 0,
            bottom: viewport.insets.bottom, trailing: isHorizontal ? viewport.insets.trailing : 0
        )
    }

    var body: some View {
        // A large title scrolled away leaves its height to the viewport: the content does not move with
        // the viewport's top, it is scrolled.
        ScrollViewLayout(
            axes: axes, extent: extent, anchor: configuration.defaultAnchor, isMoved: isMoved,
            collapse: isVertical && viewport.insets.top > 0 ? collapse : 0
        ) {
            ScrolledTogether(content: content)
                .padding(configuration.contentMargins)
                .transformEnvironment(\.self) { [axes, outerScroll, registry, isVertical, viewport, collapse, reveal, requests] environment in
                    requests.axes = axes
                    requests.parent = outerScroll
                    requests.beginsAtEnd = environment.scrollConfiguration.defaultAnchor.map { $0.x > 0 && axes.contains(.horizontal) || $0.y > 0 && axes.contains(.vertical) } ?? false
                    environment.scrollHost = requests
                    environment.lazyRegistry = registry
                    environment.scrollPositionLink = nil
                    environment.isScrollTargetLayout = false
                    if isVertical { environment.scrollReveal = reveal }
                    environment.listReveal = nil
                    environment.scrollConfiguration.defaultAnchor = nil
                    environment.scrollConfiguration.targetBehavior = nil
                    environment.scrollConfiguration.contentMargins = EdgeInsets()
                    environment.scrollConfiguration.contentMarginEdges = []
                    if viewport.size != .zero {
                        environment.containerRelativeSize = CGSize(
                            width: viewport.size.width,
                            height: viewport.size.height - (isVertical && viewport.insets.top > 0 ? collapse : 0)
                        )
                    }
                    // The bars follow the outermost scroll view.
                    guard isVertical else { return }
                    environment.navigationBarScroll = nil
                    if isVertical { environment.tabBarFollower = nil }
                    environment.navigationBarCollapse = 0
                    environment.isUnderLargeTitle = false
                }
                .transformPreference(ContentUnderBottomBarKey.self) { [isVertical] in if isVertical { $0 = false } }
                // The safe area is the scroll view's: what is in it scrolls through it, and a row's
                // background does not reach into it. Past the sides of one that scrolls across there is the safe area still
                // (motu's Thirteenths, run 53131643053: a background under the status bar).
                .modifier(_SafeAreaInsetsModifier(elements: [], nextInsets: isVertical ? .empty : nil))
                .onGeometryChange(for: CGSize.self, of: { $0.size }) { _ in
                    keepInBounds()
                    tellBars()
                    position?.contentResized?(state)
                }
                .modifier(ScrollIDScope(registry: registry))
                .coordinateSpace(.named(ScrollReveal.content))
                .modifier(ScrollContentOrigin(host: requests))
                .offset(x: -offsetX, y: -offsetY)
        }
        .modifier(ScrollViewPlatformGroup(clipOutsets: outsets))
        .modifier(ScrollViewHitClip(outsets: outsets))
        .holdsPinnedViews(of: requests)
        .onGeometryChange(for: ScrollViewport.self, of: { ScrollViewport(size: $0.size, insets: $0.safeAreaInsets) }) {
            viewport = $0
            tellBars(touching: $0.insets)
            tellLazy()
        }
        .onGeometryChange(for: Bool.self, of: { $0.frame(in: .named(TabPage.name)).minY < 1 }) {
            isAtPageTop = $0
            tellBars(isAtPageTop: $0)
        }
        .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) {
            reveal.viewport = $0
            tellLazy()
            reveal.show = { showField() }
            showField()
            // A viewport that grew around the field (a low sheet over the keyboard, peakfit's "New Exercise", motu's run
            // 52146797938) may hold what it was scrolled for.
            if reveal.field != nil, start == nil, isVertical, offsetY > extent.upper.height {
                offsetY = extent.upper.height
                tellBars()
            }
            requests.parent = outerScroll
            requests.show = { show($0, at: $1) }
            requests.move = { move(to: $0) }
            requests.showWaiting()
            if let position {
                position.host = requests
                position.retry()
            }
        }
        .transformPreference(ContentUnderBottomBarKey.self) { [isUnderBottomBar] in $0 = $0 || isUnderBottomBar }
        .transformPreference(ScrollStateKey.self) { [state] in $0 = state }
        // A finger scrolls from anywhere in the viewport, between its rows and below them too.
        // (Behind the content: a shape of the scroll view's own would be its rows' accessibility frame.)
        .background { Color.clear.contentShape(Rectangle()).accessibilityHidden(true) }
        .highPriorityGesture(
            // From the finger's first 5 points, as the oracle's scroll view: its content moves on the
            // first 5-point step of a finger and follows the whole translation (motu's ScrollMotionProbe,
            // captures 50755749498 and 50921653622: finger 5, content 2.67 past the edge, banded).
            // Under a navigation bar, in the window: the viewport's top moves as a large title collapses, and
            // a finger measured from it would seem to move with it.
            DragGesture(minimumDistance: 5, coordinateSpace: isVertical && navigationBar != nil ? .global : .local)
                .scrollsContent(if: { value in MainActor.assumeIsolated { isAlong(value) } })
                .onChanged { value in
                    if isRowHeld {
                        reveal.rows.moved(by: value.translation)
                        return
                    }
                    if start == nil, listReveal != nil, reveal.rows.begin(at: inWindow(value.startLocation), by: value.translation) {
                        isRowHeld = true
                        reveal.rows.moved(by: value.translation)
                        return
                    }
                    if start == nil {
                        // A finger stops a fling or a bounce where it shows the content.
                        var stop = Transaction(animation: nil)
                        stop.disablesAnimations = true
                        withTransaction(stop) {
                            if let x = shownX.take() { offsetX = x }
                            if let y = shownY.take() { offsetY = y }
                            if configuration.defaultAnchor != nil, !isMoved {
                                (offsetX, offsetY) = (extent.start.width, extent.start.height)
                                isMoved = true
                            }
                        }
                    }
                    let from = start ?? CGSize(width: offsetX, height: offsetY)
                    if start == nil, let sheetPull, axes.contains(.vertical), abs(value.translation.height) > abs(value.translation.width) {
                        isPullingSheet = value.translation.height > 0 ? from.height <= 0 : sheetPull.isLarger
                    }
                    start = from
                    reveal.before = nil
                    if isPullingSheet { return }
                    if axes.contains(.horizontal) {
                        offsetX = ScrollMotion.banded(from.width - followed(value.translation.width), in: bounds(.horizontal))
                    }
                    if axes.contains(.vertical) {
                        offsetY = ScrollMotion.banded(from.height - followed(value.translation.height), in: bounds(.vertical))
                        tellBars()
                    }
                }
                .onEnded { value in
                    if isRowHeld {
                        isRowHeld = false
                        reveal.rows.ended(by: value.translation, velocity: value.velocity)
                        return
                    }
                    let from = start ?? CGSize(width: offsetX, height: offsetY)
                    start = nil
                    if isPullingSheet {
                        isPullingSheet = false
                        sheetPull?.ended(value.translation.height)
                        return
                    }
                    let target = target(from: from, value)
                    if axes.contains(.horizontal) {
                        let raw = from.width - followed(value.translation.width)
                        release($offsetX, raw: raw, velocity: -value.velocity.width, target: target?.x, bounds: bounds(.horizontal), shown: shownX)
                    }
                    if axes.contains(.vertical) {
                        let raw = from.height - followed(value.translation.height)
                        release($offsetY, raw: raw, velocity: -value.velocity.height, target: target?.y, bounds: bounds(.vertical), shown: shownY)
                    }
                }
        )
    }

    /// Whether a finger goes where this scrolls: a carousel in a page is moved sideways, and the page up and down. A row
    /// of a list may slide aside.
    private func isAlong(_ value: DragGesture.Value) -> Bool {
        let across = abs(value.translation.width), down = abs(value.translation.height)
        if axes == .horizontal { return across >= down }
        guard axes == .vertical, across > down else { return true }
        return listReveal != nil && reveal.rows.takes(value.translation, at: inWindow(value.startLocation))
    }

    /// How far the content follows a finger that has gone `distance` (ScrollDragHold).
    private func followed(_ distance: CGFloat) -> CGFloat { CGFloat(ScrollDragHold.followed(Double(distance))) }

    /// What `onScrollGeometryChange` and `onScrollPhaseChange` are told: the offset is where the content begins under
    /// the bars, as UIScrollView's.
    private var state: ScrollState {
        let atStart = configuration.defaultAnchor != nil && !isMoved
        return ScrollState(
            geometry: ScrollGeometry(
                contentOffset: CGPoint(
                    x: (atStart ? extent.start.width : offsetX) - viewport.insets.leading,
                    y: (atStart ? extent.start.height : offsetY) - viewport.insets.top
                ),
                contentSize: extent.content,
                contentInsets: viewport.insets,
                containerSize: CGSize(
                    width: viewport.size.width + viewport.insets.leading + viewport.insets.trailing,
                    height: viewport.size.height + viewport.insets.top + viewport.insets.bottom
                )
            ),
            phase: start == nil ? .idle : .interacting
        )
    }

    /// Moves the content to show `rect`, in the content's coordinates; false without a size to show it in.
    private func show(_ rect: CGRect, at anchor: UnitPoint?) -> Bool {
        let size = extent.viewport
        guard size.width > 0, size.height > 0 else { return false }
        guard start == nil else { return true }
        func rest(_ here: CGFloat, _ low: CGFloat, _ length: CGFloat, _ visible: CGFloat, _ anchor: CGFloat?, _ upper: CGFloat) -> CGFloat {
            var offset = here
            if let anchor {
                offset = low + anchor * (length - visible)
            } else if low < here {
                offset = low
            } else if low + length > here + visible {
                offset = low + length - visible
            }
            return min(max(offset, 0), upper)
        }
        let atStart = configuration.defaultAnchor != nil && !isMoved
        let x = shownX.take() ?? (atStart ? extent.start.width : offsetX), y = shownY.take() ?? (atStart ? extent.start.height : offsetY)
        let upper = extent.upper
        let toX = axes.contains(.horizontal) ? rest(x, rect.minX, rect.width, size.width, anchor?.x, upper.width) : x
        let toY = axes.contains(.vertical) ? rest(y, rect.minY, rect.height, size.height, anchor?.y, upper.height) : y
        // Under the small bar (TwentySix, ios-apps-26 run 53256070733; not told for iOS 18).
        let title = _HeadlessLook.isGlass && anchor != nil && toY > 0 ? navigationBar?.titleHeight ?? 0 : 0
        settle(from: CGPoint(x: x, y: y), at: CGPoint(x: toX, y: min(toY + title, upper.height)))
        return true
    }

    private func settle(from here: CGPoint, at there: CGPoint) {
        guard here != there else { return }
        reveal.before = nil
        isMoved = true
        offsetX = there.x
        offsetY = there.y
        tellBars()
    }

    /// Moves the content to a place; false without a size to show it in.
    private func move(to place: ScrollPlace) -> Bool {
        guard extent.viewport.width > 0, extent.viewport.height > 0 else { return false }
        guard start == nil else { return true }
        let atStart = configuration.defaultAnchor != nil && !isMoved, upper = extent.upper
        let here = CGPoint(x: shownX.take() ?? (atStart ? extent.start.width : offsetX), y: shownY.take() ?? (atStart ? extent.start.height : offsetY))
        var there = here
        switch place {
        case .edge(.top): there.y = 0
        case .edge(.bottom): there.y = upper.height
        case .edge(.leading): there.x = 0
        case .edge(.trailing): there.x = upper.width
        // Below its start, from under the small bar: what is scrolled to is under it (motu's Pins, run 52920385358: 52
        // further than from under the large title).
        case let .offset(x, y): there = CGPoint(x: x ?? here.x, y: y.map { $0 > 0 ? $0 + (navigationBar?.titleHeight ?? 0) : $0 } ?? here.y)
        }
        settle(from: here, at: CGPoint(
            x: axes.contains(.horizontal) ? min(max(there.x, 0), upper.width) : here.x,
            y: axes.contains(.vertical) ? min(max(there.y, 0), upper.height) : here.y
        ))
        return true
    }

    /// Content that became shorter than it is scrolled is scrolled to its end (todomvc-swiftui's "Active", motu's ios-apps run
    /// 52938910073: two rows are left of twelve, at the top), a fling that was on its way with it. A finger has its own way back.
    private func keepInBounds() {
        guard start == nil, extent.viewport.width > 0, extent.viewport.height > 0 else { return }
        let upper = extent.upper
        if axes.contains(.horizontal), offsetX > upper.width { _ = shownX.take(); offsetX = upper.width }
        if axes.contains(.vertical), offsetY > upper.height { _ = shownY.take(); offsetY = upper.height }
    }

    /// Moves the content so that the edited field is seen.
    private func showField() {
        guard isVertical, start == nil else { return }
        let isAtStart = configuration.defaultAnchor != nil && !isMoved
        let here = isAtStart ? extent.start.height : offsetY
        // From where it was: a sheet the field is in comes up under the keyboard, and has more room once it is there (not-now,
        // ios-apps run 53045986155).
        let from = reveal.before ?? here
        let distance = reveal.distance(from: from, collapse: viewport.insets.top > 0 ? collapse : 0)
        guard distance != 0 || reveal.before != nil else { return }
        let target = min(max(from + distance, 0), max(extent.upper.height, 0))
        guard target != here else { return }
        if isAtStart {
            (offsetX, offsetY) = (extent.start.width, extent.start.height)
            isMoved = true
        }
        reveal.goes(from: from)
        withAnimation(.easeInOut(duration: 0.25)) {
            offsetY = target
            tellBars()
        }
    }

    /// Tells the lazy containers in it what shows.
    private func tellLazy() {
        let frame = reveal.viewport, insets = outsets
        guard !frame.isEmpty else { return }
        requests.viewport = CGRect(
            x: frame.minX - insets.leading, y: frame.minY - insets.top,
            width: frame.width + insets.leading + insets.trailing, height: frame.height + insets.top + insets.bottom
        )
    }

    /// Tells the bars this viewport touches where the content is.
    private func tellBars(touching insets: EdgeInsets? = nil, isAtPageTop: Bool? = nil) {
        guard isVertical else { return }
        let insets = insets ?? viewport.insets
        let offset = configuration.defaultAnchor != nil && !isMoved ? extent.start.height : offsetY
        if insets.top > 0 { navigationBar?.moved(offset) }
        tabBar?.moved(offset)
        // The bar at the bottom follows a scroll view that begins under what is over the page, or at its top: over one
        // with something of the page above it, it has no background (rick-and-morty's characters under their filter,
        // motu's run 52068125286; its other two lists have one). The top is the tab's own, wherever the tabs are (its Smalls,
        // run 52091484155, 92 points down). A list alone: what scrolls under a line of its page has it as any other
        // (WeeklyRecipePlanning's week and pocketchem's table, run 52839443848).
        let isPages = insets.top > 0 || listReveal == nil || isAtPageTop ?? self.isAtPageTop
        // Half a pixel at the largest scale is not content left.
        let isUnder = isPages && insets.bottom > 0 && extent.upper.height - offset > 1.0 / 6
        if isUnderBottomBar != isUnder { isUnderBottomBar = isUnder }
    }

    /// The offsets the content can rest at along `axis`, and the viewport's length along it.
    private func bounds(_ axis: Axis) -> ScrollMotion.Bounds {
        axis == .horizontal
            ? ScrollMotion.Bounds(upper: extent.upper.width, viewport: extent.viewport.width)
            : ScrollMotion.Bounds(upper: extent.upper.height, viewport: extent.viewport.height)
    }

    /// Where the finger is in the window, from where the gesture says it is.
    private func inWindow(_ point: CGPoint) -> CGPoint {
        guard !(axes.contains(.vertical) && navigationBar != nil) else { return point }
        return CGPoint(x: point.x + reveal.viewport.minX, y: point.y + reveal.viewport.minY)
    }

    /// Where a `scrollTargetBehavior` has the content come to rest, for a finger lifted as `value` after a
    /// drag that began with the content at `from`: nil without a behavior.
    private func target(from: CGSize, _ value: DragGesture.Value) -> CGPoint? {
        guard let behavior = configuration.targetBehavior else { return nil }
        func rest(_ axis: Axis, _ from: CGFloat, _ translation: CGFloat, _ velocity: CGFloat) -> CGFloat {
            let translation = followed(translation)
            guard axes.contains(axis == .horizontal ? .horizontal : .vertical) else { return from }
            let bounds = bounds(axis), here = ScrollMotion.banded(from - translation, in: bounds)
            return ScrollMotion(from: here, velocity: -velocity, bounds: bounds)?.rest ?? here
        }
        let original = ScrollTarget(rect: CGRect(origin: CGPoint(x: from.width, y: from.height), size: extent.viewport))
        var target = ScrollTarget(rect: CGRect(
            x: rest(.horizontal, from.width, value.translation.width, value.velocity.width),
            y: rest(.vertical, from.height, value.translation.height, value.velocity.height),
            width: extent.viewport.width, height: extent.viewport.height
        ))
        behavior.updateTarget(&target, context: ScrollTargetBehaviorContext(
            originalTarget: original,
            velocity: CGVector(dx: -value.velocity.width, dy: -value.velocity.height),
            contentSize: extent.content, containerSize: extent.viewport, axes: axes, environment: environment,
            targets: registry.targets(in: requests) { $0 }.map(\.frame), margins: configuration.contentMargins
        ))
        return target.rect.origin
    }

    /// The finger lifted: the offset where the finger left it, then on as UIScrollView moves it.
    /// `velocity` is the content's (the finger's, reversed), in points a second.
    private func release(
        _ offset: Binding<CGFloat>,
        raw: CGFloat,
        velocity: CGFloat,
        target: CGFloat? = nil,
        bounds: ScrollMotion.Bounds,
        shown: ScrollMotion.Shown
    ) {
        let here = ScrollMotion.banded(raw, in: bounds)
        offset.wrappedValue = here
        tellBars()
        // To another rest: at the velocity that decays there.
        var velocity = velocity
        if let target, here >= 0, here <= bounds.upper {
            velocity = (min(max(target, 0), bounds.upper) - here) * CGFloat(ScrollMotion.decayRate)
        }
        guard let motion = ScrollMotion(from: here, velocity: velocity, bounds: bounds, shown: shown) else { return }
        withAnimation(Animation(motion)) {
            offset.wrappedValue = motion.rest
            tellBars()
        }
    }
}

/// How UIScrollView moves its content once the finger lifts, and how it follows a finger past an edge,
/// as the oracle's are measured (motu's ScrollMotionProbe).
struct ScrollMotion: CustomAnimation {
    /// Where the content can rest along one axis, `0 ... upper`, and the viewport's length.
    struct Bounds: Hashable, Sendable {
        var upper: CGFloat
        var viewport: CGFloat
    }

    /// The normal deceleration rate: the velocity left after each millisecond.
    static let deceleration: Double = 0.998

    /// How a finger past an edge moves the content: `(1 − 1 / (x·c / d + 1))·d` for a finger `x` past
    /// it, `d` the viewport's length, the further the less.
    static let band: CGFloat = 0.55

    /// The bounce back to an edge: a critically damped spring of natural frequency 10.07 a second
    /// (stiffness 101.4, damping 20.14, mass 1), which a finger lifted past an edge leaves moving back at
    /// 10.07 times its distance past the edge, plus 0.64 of the finger's own velocity. The oracle's
    /// content follows it within 2.8 points back from 134 to 156 points past an edge, lifted still and
    /// lifted at 1567 points a second (capture 50748798611, its four releases; with the finger's whole
    /// velocity, or none, it is 2.3 and 13.7 points off at most).
    static let bounceFrequency: Double = 10.07
    static let bounceFingerShare: Double = 0.637

    /// Where a running motion last showed the content (nil once it is done), for a finger that stops
    /// it there; not part of the motion's identity.
    final class Shown: @unchecked Sendable {
        var offset: CGFloat?

        /// The offset shown, and the motion forgotten.
        func take() -> CGFloat? {
            defer { offset = nil }
            return offset
        }
    }

    var from: CGFloat
    var velocity: CGFloat
    var bounds: Bounds
    /// Where it comes to rest.
    var rest: CGFloat
    var shown: Shown

    static func == (lhs: ScrollMotion, rhs: ScrollMotion) -> Bool {
        lhs.from == rhs.from && lhs.velocity == rhs.velocity && lhs.bounds == rhs.bounds && lhs.shown === rhs.shown
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(from)
        hasher.combine(velocity)
        hasher.combine(bounds)
    }

    /// The motion from `from` at `velocity`, nil when there is none (at rest inside its bounds, or too
    /// slow to move half a point).
    init?(from: CGFloat, velocity: CGFloat, bounds: Bounds, shown: Shown = Shown()) {
        self.from = from
        self.velocity = velocity
        self.bounds = bounds
        self.shown = shown
        if from < 0 || from > bounds.upper {
            rest = from < 0 ? 0 : bounds.upper
        } else {
            let travel = Double(velocity) / Self.decayRate
            guard abs(travel) >= 0.5 else { return nil }
            rest = min(max(from + CGFloat(travel), 0), bounds.upper)
            if rest == from { return nil }
        }
    }

    /// −1000·ln r: the velocity's decay rate per second.
    static var decayRate: Double { -1000 * log(deceleration) }

    /// A finger at `raw` (where it would put the content with no edge) puts the content here.
    static func banded(_ raw: CGFloat, in bounds: Bounds) -> CGFloat {
        let d = max(bounds.viewport, 1)
        func band(_ x: CGFloat) -> CGFloat { (1 - 1 / (x * Self.band / d + 1)) * d }
        if raw < 0 { return -band(-raw) }
        if raw > bounds.upper { return bounds.upper + band(raw - bounds.upper) }
        return raw
    }

    /// The offset `t` seconds after the release.
    func offset(at t: Double) -> (offset: CGFloat, done: Bool) {
        let edge: CGFloat = from < 0 ? 0 : (from > bounds.upper ? bounds.upper : .nan)
        if !edge.isNaN {
            let past = Double(from - edge)
            let v0 = -Self.bounceFrequency * past + Self.bounceFingerShare * Double(velocity)
            let (x, done) = Self.bounce(from: CGFloat(past), velocity: v0, at: t)
            return (edge + x, done)
        }
        // Inside its bounds: x(t) = x0 + v·(1 − e^(−kt)) / k, until it would cross an edge.
        let k = Self.decayRate
        let v = Double(velocity)
        func at(_ t: Double) -> Double { Double(from) + v * (1 - exp(-k * t)) / k }
        let limit = v > 0 ? Double(bounds.upper) : 0
        let reaches = v > 0 ? Double(from) + v / k > limit : Double(from) + v / k < limit
        if reaches {
            // When it crosses the edge, and its velocity there: then the bounce from the edge.
            let remaining = 1 - (limit - Double(from)) * k / v
            let crossing = -log(remaining) / k
            if t >= crossing {
                let (x, done) = Self.bounce(from: 0, velocity: v * remaining, at: t - crossing)
                return (CGFloat(limit) + x, done)
            }
            return (CGFloat(at(t)), false)
        }
        let x = at(t)
        // Done once it is within half a point of its rest and slower than a point a second.
        return (CGFloat(x), abs(v * exp(-k * t)) < 1 && abs(Double(rest) - x) < 0.5)
    }

    /// The bounce toward an edge from `x0` past it, leaving at `v0`: a critically damped spring,
    /// x(t) = (x0 + (v0 + ωx0)·t)·e^(−ωt).
    private static func bounce(from x0: CGFloat, velocity v0: Double, at t: Double) -> (CGFloat, Bool) {
        let w = bounceFrequency
        let x = Double(x0)
        let value = (x + (v0 + w * x) * t) * exp(-w * t)
        let speed = ((v0 + w * x) - w * (x + (v0 + w * x) * t)) * exp(-w * t)
        return (CGFloat(value), abs(value) < 0.25 && abs(speed) < 1)
    }

    func animate<V>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? where V: VectorArithmetic {
        let total = Double(rest - from)
        guard total != 0 else { return nil }
        let (offset, done) = offset(at: time)
        if done {
            shown.offset = nil
            return nil
        }
        shown.offset = offset
        return value.scaled(by: Double(offset - from) / total)
    }
}

/// What SwiftUI puts a scroll view's content in on iOS: a platform group, its UIScrollView, which
/// clips to the scroll view's bounds (SWIFTUI_PRINT_TREE prints `(item … #:required true (effect
/// #:platform-group …))` where a clip would be: SettleKit's YouPicker, oracle run 49976586837).
/// Off UIKit there is no view to make: the group draws its list clipped to its size, and as far past it as
/// the viewport touches a safe area: the content goes on under the bars and the home indicator (motu's
/// TabBarProbe and ScrollEdgeProbe, capture 51113133664).
private struct ScrollViewPlatformGroup: RendererEffect, PlatformGroupFactory, PlatformGroupClipping {
    var clipOutsets: EdgeInsets

    var viewType: any Any.Type { Self.self }

    func effectValue(size: CGSize) -> DisplayList.Effect {
        .platformGroup(self)
    }

    func makePlatformGroup() -> AnyObject? { nil }

    func needsUpdateFor(newValue: any PlatformGroupFactory) -> Bool { false }

    func updatePlatformGroup(_ view: inout AnyObject) {}

    func platformGroupContainer(_ view: AnyObject) -> AnyObject { view }

    func renderPlatformGroup(
        _ list: DisplayList,
        in ctx: GraphicsContext,
        size: CGSize,
        renderer: DisplayList.GraphicsRenderer
    ) {
        var ctx = ctx
        ctx.clip(to: Path(CGRect(
            x: -clipOutsets.leading, y: -clipOutsets.top,
            width: size.width + clipOutsets.leading + clipOutsets.trailing,
            height: size.height + clipOutsets.top + clipOutsets.bottom
        )))
        renderer.render(list: list, in: &ctx)
    }
}
#endif

/// The content as one view: what is asked of several (a padding) is asked of the stack they make, not of each (motu's
/// recording of grid-compositional-layout, ios-apps run 52254263390).
private struct ScrolledTogether<Content: View>: View, UnaryView, PrimitiveView {
    var content: Content

    nonisolated static func _makeView(view: _GraphValue<Self>, inputs: _ViewInputs) -> _ViewOutputs {
        Content._makeView(view: view[offset: { .of(&$0.content) }], inputs: inputs)
    }
}

/// The content at the scroll view's initial offset: unlimited along the scroll axes, pinned to the
/// leading and top edges.
private struct ScrollViewLayout: Layout {
    var axes: Axis.Set
    /// Where the layout says how far the content can scroll.
    #if !(canImport(CoreText) && canImport(Darwin))
    var extent: ScrollExtent?
    /// What of the content shows first (`defaultScrollAnchor(_:)`), until it `isMoved`; content smaller
    /// than the viewport stays there.
    var anchor: UnitPoint?
    var isMoved = false
    /// How much taller the viewport is than under the whole navigation bar.
    var collapse: CGFloat = 0
    #endif

    private func contentProposal(_ proposal: ProposedViewSize) -> ProposedViewSize {
        ProposedViewSize(
            width: axes.contains(.horizontal) ? nil : proposal.width,
            height: axes.contains(.vertical) ? nil : proposal.height
        )
    }

    /// What is next to a scroll view is as far as from any view, whatever it scrolls (motu's recording of EasyCrypto, run
    /// 51589440962: 8 points under titles of 22 that scroll sideways, where the titles alone ask 13). Only the text it is
    /// under says how far: 17⅓ below a title, 21 below a large title (motu's Scrolls, run 51873914604).
    func spacing(subviews: Subviews, cache: inout ()) -> ViewSpacing {
        var spacing = Spacing(minima: [:])
        spacing.incorporate(.top, of: Spacing())
        return ViewSpacing(spacing)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let content = subviews.reduce(CGSize.zero) { size, subview in
            let fitted = subview.sizeThatFits(contentProposal(proposal))
            return CGSize(width: max(size.width, fitted.width), height: max(size.height, fitted.height))
        }
        return CGSize(
            width: axes.contains(.horizontal) ? (proposal.width ?? content.width) : content.width,
            height: axes.contains(.vertical) ? (proposal.height ?? content.height) : content.height
        )
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let content = subviews.reduce(CGSize.zero) { size, subview in
            let fitted = subview.sizeThatFits(contentProposal(ProposedViewSize(bounds.size)))
            return CGSize(width: max(size.width, fitted.width), height: max(size.height, fitted.height))
        }
        #if !(canImport(CoreText) && canImport(Darwin))
        extent?.content = content
        extent?.viewport = bounds.size
        extent?.collapse = collapse
        var origin = CGPoint(x: bounds.minX, y: bounds.minY + collapse)
        if let anchor, content.width.isFinite, content.height.isFinite, bounds.width.isFinite, bounds.height.isFinite {
            let room = CGSize(width: content.width - bounds.width, height: content.height - (bounds.height - collapse))
            let start = CGSize(
                width: axes.contains(.horizontal) ? anchor.x * room.width : 0,
                height: axes.contains(.vertical) ? anchor.y * room.height : 0
            )
            extent?.start = CGSize(width: max(0, start.width), height: max(0, start.height))
            if !isMoved || room.width < 0 { origin.x -= start.width }
            if !isMoved || room.height < 0 { origin.y -= start.height }
        }
        #else
        let origin = bounds.origin
        #endif
        for subview in subviews {
            subview.place(
                at: origin,
                anchor: .topLeading,
                proposal: contentProposal(ProposedViewSize(bounds.size))
            )
        }
    }
}

@available(*, unavailable)
extension ScrollView: Sendable {}
