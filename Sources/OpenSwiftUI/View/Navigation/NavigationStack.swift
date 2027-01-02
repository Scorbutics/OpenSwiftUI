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

// MARK: - NavigationStack

@available(OpenSwiftUI_v4_0, *)
public struct NavigationStack<Data, Root>: View where Root: View {
    var root: Root

    /// The path the stack presents, as its app gave it.
    @Binding
    private var path: Data

    /// The path of a stack given none, which value links append to.
    @State
    private var ownPath: [AnyHashable] = []

    /// Reads and makes the app's path; nil for a stack given none.
    private var access: NavigationPathAccess<Data>?

    /// What `navigationDestination(for:)` inside the stack said to show for a value.
    @State
    private var destinations = NavigationDestinations()

    /// What links pushed on the root, bottom first.
    @State
    private var pushed: [NavigationPushed] = []

    /// Each level's title, by depth: what the level above shows on its back button, and how a title that
    /// does not say is displayed there.
    @State
    private var titles: [Int: NavigationLevelTitle] = [:]

    /// How far the back swipe has moved the top level, as a fraction of the stack's width (0: none).
    @State
    private var swipe: CGFloat = 0

    /// The stack's width, which the back swipe is measured against.
    @State
    private var width: CGFloat = 0

    @Environment(\.isNavigationSplitDetail)
    private var isSplitDetail

    @Environment(\.isInNavigationLevel)
    private var isInAnotherLevel

    @Environment(\.navigationBackAround)
    private var backAround

    public init(@ViewBuilder root: () -> Root) where Data == NavigationPath {
        self.root = root()
        _path = .constant(NavigationPath())
    }

    /// Creates a navigation stack that manages its presented views with a binding to a navigation
    /// path.
    public init(path: Binding<NavigationPath>, @ViewBuilder root: () -> Root) where Data == NavigationPath {
        self.root = root()
        _path = path
        access = NavigationPathAccess(
            values: { $0.elements.map(\.value) },
            truncate: { path, count in path.removeLast(path.count - count) },
            append: { path, value in path.append(value) }
        )
    }

    /// Creates a navigation stack with homogeneous navigation state that you can control.
    public init(path: Binding<Data>, @ViewBuilder root: () -> Root)
        where Data: MutableCollection, Data: RandomAccessCollection, Data: RangeReplaceableCollection, Data.Element: Hashable {
        self.root = root()
        _path = path
        access = NavigationPathAccess(
            values: { $0.map { AnyHashable($0) } },
            truncate: { path, count in path.removeLast(path.count - count) },
            // A value of another type than the path's is not presented, as on iOS.
            append: { path, value in if let element = value.value.base as? Data.Element { path.append(element) } }
        )
    }

    /// What is presented over the root, bottom first.
    private var values: [AnyHashable] { access?.values(path) ?? ownPath }

    public var body: some View {
        let stack = $pushed
        // Every level stays in the graph (its state kept, as the navigation controller keeps the
        // views under the top one); only the top one is seen, touched and read.
        // What is on the stack: the levels popped but still sliding out are drawn over it, untouched.
        let count = pushed.filter { !$0.leaving }.count
        ZStack {
            NavigationLevel(
                content: root,
                depth: 0,
                isTop: count == 0,
                isShown: count <= 1,
                cover: cover(depth: 0),
                width: width,
                isBarLeaving: isBarLeaving(depth: 0),
                back: isSplitDetail ? backAround : nil,
                inheritedMode: nil
            )
            .modifier(NavigationLevelDestinations(level: 0, destinations: destinations))
            .modifier(NavigationRootBackground())
            ForEach(pushed) { entry in
                let depth = (pushed.firstIndex { $0.id == entry.id } ?? 0) + 1
                let isTop = !entry.leaving && depth == count
                NavigationLevel(
                    content: entry.view,
                    depth: depth,
                    isTop: isTop,
                    isShown: entry.leaving || depth >= count - 1,
                    cover: entry.leaving ? 0 : cover(depth: depth),
                    width: width,
                    isBarLeaving: entry.leaving || isBarLeaving(depth: depth),
                    back: NavigationBack(title: titles[depth - 1]?.title) {
                        NavigationPushed.pop(entry.id, from: stack)
                    },
                    inheritedMode: inheritedMode(at: depth)
                )
                .modifier(NavigationLevelDestinations(level: entry.id, destinations: destinations))
                // A pushed view covers the one under it, as a view controller's view does, and slides
                // in over it from the trailing edge; popped, it slides back out.
                .background(.background)
                // Its leading edge pops it, followed by the finger (the navigation controller's
                // interactive pop gesture).
                .overlay(alignment: .leading) {
                    if isTop {
                        BackSwipeEdge(swipe: $swipe, width: width) { settling in
                            NavigationPushed.pop(entry.id, from: stack, swiped: $swipe, settling: settling)
                        }
                    }
                }
                // Pushed, it slides in from the trailing edge; popped, it slides out from where it is (a
                // level the back swipe moved, from where the finger left it), then leaves the stack.
                // Its state, not a transition: what moves it reaches its bar, which stays.
                .modifier(NavigationLevelShift(
                    fraction: entry.leaving || !entry.arrived ? 1 : (isTop ? swipe : 0),
                    width: width
                ))
            }
        }
        // (A stack in another's page takes the bar once it has pushed: what the page around it has in its own is not over
        // the pushed one: motu's recording of CatCodes, ios-apps run 52839443848.)
        .preference(key: NavigationBarTakenKey.self, value: isSplitDetail || (isInAnotherLevel && count > 0))
        .background(GeometryReader { proxy in
            Color.clear.preference(key: NavigationStackWidthKey.self, value: proxy.size.width)
        })
        .onPreferenceChange(NavigationStackWidthKey.self) { width = $0 }
        .transformPreference(NavigationStackWidthKey.self) { $0 = 0 }
        .onPreferenceChange(NavigationLevelTitlesKey.self) { titles = $0 }
        .transformPreference(NavigationLevelTitlesKey.self) { $0 = [:] }
        .environment(\.navigationPush, NavigationPushAction(
            push: { view, animated, onPop in NavigationPushed.push(view, on: stack, animated: animated, onPop: onPop) },
            pop: { id in NavigationPushed.pop(id, from: stack) },
            replace: { id, view in
                if let index = stack.wrappedValue.firstIndex(where: { $0.id == id }) { stack.wrappedValue[index].view = view }
            },
            append: { value in
                if let access { access.append(&path, value) } else { ownPath.append(value.value) }
            }
        ))
        // A row's list style stops at a stack: what it pushes is not in the row.
        .environment(\.isInListRow, false)
        // The stack shows its path: as it is when the stack appears, and as it changes.
        .onAppear { show(values, animated: false) }
        .onChange(of: values) { _, values in show(values, animated: true) }
        // A container: what it shows is read together, its content before its bar (the order of
        // the navigation controller's views).
        .accessibilityElement(children: .contain)
    }
}

extension NavigationStack {
    /// Pops what the path no longer holds, and pushes what it now does (the last one slides in).
    fileprivate func show(_ values: [AnyHashable], animated: Bool) {
        let shown = pushed.filter { !$0.leaving && $0.value != nil }
        let kept = zip(shown, values).prefix { $0.value == $1 }.count
        if kept < shown.count {
            // The path is what the app has just made it: not to be shortened by this pop.
            destinations.isShowingPath = true
            NavigationPushed.pop(shown[kept].id, from: $pushed)
            destinations.isShowingPath = false
        }
        let destinations = destinations
        for index in kept ..< max(kept, values.count) {
            let value = values[index]
            let model = destinations.show(value)
            model.id = NavigationPushed.push(
                AnyView(NavigationValueDestination(model: model, destinations: destinations)),
                value: value, on: $pushed, animated: animated && index == values.count - 1
            ) {
                // Popped by its back button, a swipe or `dismiss`: the path loses it, and what was over it.
                guard !destinations.isShowingPath, self.values.count > index else { return }
                if let access { access.truncate(&path, index) } else { ownPath.removeLast(ownPath.count - index) }
            }
        }
    }

    /// How the level at `depth` displays its title when it does not say: as the one under it, and in the bar when that is
    /// a root with no title to be large (motu's recording of Prism, run 52295524309: "Basic" pushed over it at 179.67, 68).
    fileprivate func inheritedMode(at depth: Int) -> ToolbarTitleDisplayMode.Role? {
        guard let under = titles[depth - 1] else { return nil }
        return under.mode ?? (depth == 1 && under.title == nil ? .inline : nil)
    }

    /// How far a level is covered by the one over it (1 covered, 0 on top): the level under the top
    /// one is uncovered as the back swipe moves the top one away.
    fileprivate func cover(depth: Int) -> CGFloat {
        let active = pushed.filter { !$0.leaving }
        if depth == active.count { return 0 }
        // Under the top one: covered once it has slid in, uncovered as the back swipe moves it.
        if depth == active.count - 1 { return active.last?.arrived == false ? 0 : 1 - swipe }
        return 1
    }

    /// Whether a level's bar is going (its level covered, or swiped away) rather than coming (pushed,
    /// uncovered by a pop or a swipe): its fade runs the other way (NavigationBarTransit).
    fileprivate func isBarLeaving(depth: Int) -> Bool {
        let count = pushed.filter { !$0.leaving }.count
        if depth == count { return swipe > 0 }
        if depth == count - 1 { return swipe == 0 }
        return true
    }
}

private struct NavigationStackWidthKey: PreferenceKey {
    static var defaultValue: CGFloat { 0 }

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

/// What a level's content says to show for the path's values, told to the stack and kept from what is around it.
private struct NavigationLevelDestinations: ViewModifier {
    var level: Int
    var destinations: NavigationDestinations

    func body(content: Content) -> some View {
        content
            .onPreferenceChange(NavigationDestinationsKey.self) { destinations.declare($0, by: level) }
            .transformPreference(NavigationDestinationsKey.self) { $0 = NavigationDestinationsKey.defaultValue }
            // Popped, it is gone for good; the root comes back when its stack does.
            .onDisappear { if level != 0 { destinations.forget(level) } }
    }
}

/// A level moved along the stack's width, by a fraction of it (toward the trailing edge as it is pushed,
/// popped or swiped; toward the leading edge, 30 % at most, as it is covered). Its bar stays where it is,
/// as the navigation controller's does: what the level moved is told to it (`navigationLevelShift`).
private struct NavigationLevelShift: AnimatableModifier {
    var fraction: CGFloat
    var width: CGFloat

    var animatableData: CGFloat {
        get { fraction }
        set { fraction = newValue }
    }

    func body(content: Content) -> some View {
        let dx = fraction * width
        content
            .transformEnvironment(\.navigationLevelShift) { $0 += dx }
            .modifier(NavigationLevelTranslation(dx: dx))
    }
}

/// The level drawn `dx` along: a transform, as the oracle's layers move (unrounded, between pixels).
private struct NavigationLevelTranslation: GeometryEffect {
    var dx: CGFloat

    nonisolated func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: dx, y: 0))
    }
}

private struct NavigationLevelShiftKey: EnvironmentKey {
    static var defaultValue: CGFloat { 0 }
}

extension EnvironmentValues {
    /// How far the level's motion has moved it along the stack's width, in points (0 at rest).
    var navigationLevelShift: CGFloat {
        get { self[NavigationLevelShiftKey.self] }
        set { self[NavigationLevelShiftKey.self] = newValue }
    }
}

/// How a bar's contents come and go as its level is pushed, popped or uncovered. The oracle's
/// navigation bar does not move with the levels: its items fade, and an arriving inline title slides
/// in from the trailing margin, over 0.35 s on the curve (0.25, 0.1, 0.25, 1), while the levels move
/// on their spring (motu's NavigationMotionProbe, captures 50736231446 and 50921653622: the bar's
/// layers' animations, d=0.350 with that curve; the inline title from +206.67 points, its leading
/// edge at the trailing margin, and back).
enum NavigationBarTransit {
    static let curve = UnitCurve.bezier(
        startControlPoint: UnitPoint(x: 0.25, y: 0.1),
        endControlPoint: UnitPoint(x: 0.25, y: 1)
    )
    static let duration = 0.35
    /// The push's spring (`NavigationPushed.slide`): critically damped, ω = √(1000/3).
    static let omega = (1000.0 / 3).squareRoot()

    /// How far the bar of a level moved by `shift` has come (0 gone, 1 shown): the time the push's
    /// spring has taken to move the level that far, on the bar's curve; a bar `leaving`, from the
    /// other end. A push and a pop give the oracle's fade at each instant; a back swipe, a fade that
    /// follows the finger.
    static func arrival(shift: CGFloat, width: CGFloat, leaving: Bool = false) -> CGFloat {
        guard width > 0, shift != 0 else { return 1 }
        // Moved toward the trailing edge: pushed in, popped or swiped out. Toward the leading edge:
        // covered, 30 % of the width when it is.
        let moved = shift > 0 ? 1 - shift / width : 1 + shift / (0.3 * width)
        let shown = Double(min(max(moved, 0), 1))
        if shown >= 1 { return 1 }
        if shown <= 0 { return 0 }
        // How far the motion has gone: toward shown, or away from it.
        let progress = leaving ? 1 - shown : shown
        var early = 0.0, late = 2.0
        for _ in 0 ..< 40 {
            let time = (early + late) / 2
            if 1 - (1 + omega * time) * exp(-omega * time) < progress { early = time } else { late = time }
        }
        let eased = CGFloat(curve.value(at: min(early / duration, 1)))
        return leaving ? 1 - eased : eased
    }
}

/// An inline title arriving in a bar: `away` of the way from where it rests to its leading edge at the
/// trailing margin.
private struct NavigationInlineTitleArrival: GeometryEffect {
    var away: CGFloat
    var barWidth: CGFloat

    nonisolated func effectValue(size: CGSize) -> ProjectionTransform {
        let distance = barWidth / 2 - NavigationBar.margin + size.width / 2
        return ProjectionTransform(CGAffineTransform(translationX: away * distance, y: 0))
    }
}

/// The leading edge of the top pushed level, where a finger starts the back swipe: the level follows
/// it, and lifted past the middle (or flicked toward the trailing edge) it pops; otherwise it goes
/// back.
private struct BackSwipeEdge: View {
    @Binding var swipe: CGFloat
    var width: CGFloat
    var pop: @MainActor (_ settling: Animation) -> Void

    /// Where, of the width, a lifted finger pops the level, and how fast (points a second) one lifted
    /// before that does. The oracle's (motu's BackSwipeProbe, XCTest's finger from the edge of a 402-point
    /// window, capture 50951040719): at 150 points a second, lifted at 169 and 189 it goes back, at 205,
    /// 221 and 241 it pops (the middle is 201); lifted at 80, it goes back at 300 points a second and
    /// pops at 600, 1000 and 1500.
    static var popFraction: CGFloat { 0.5 }
    static var popVelocity: CGFloat { 500 }
    /// How far the finger goes before the swipe begins. The level then moves from where it was, so it
    /// trails the finger by that much (and what the finger did in its first event past it): the oracle's
    /// swipe has not begun at 14 points and has at 15, its level 15 points behind a finger at 150 points a
    /// second and 27 behind one at 800 (the same capture).
    static var slop: CGFloat { 15 }

    /// The drag the level follows, and how far the finger had gone when it began.
    @State
    private var grab: (start: CGPoint, distance: CGFloat)?

    var body: some View {
        Color.clear
            .frame(width: 20)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            // Below the bar: a back button of a chevron alone is mostly within 20 points of the edge, and a tap
            // there is its own (motu's recording of SwiftUIGraphs, run 52295524309, touched at 15 points).
            .padding(.top, NavigationBar.barHeight)
            .gesture(
                DragGesture(minimumDistance: Self.slop, coordinateSpace: .global)
                    .onChanged { value in
                        guard width > 0 else { return }
                        if grab?.start != value.startLocation {
                            grab = (value.startLocation, value.translation.width)
                        }
                        swipe = moved(value)
                    }
                    .onEnded { value in
                        guard width > 0 else { return }
                        // Where the finger is decides; where the level is, how far it has to go.
                        let fraction = min(max(value.translation.width / width, 0), 1)
                        let shown = moved(value)
                        grab = nil
                        let velocity = value.velocity.width
                        let pops = fraction > Self.popFraction || velocity > Self.popVelocity
                        let settling = NavigationPushed.settling(
                            remaining: (pops ? 1 - shown : shown) * width, speed: abs(velocity)
                        )
                        if pops {
                            pop(settling)
                        } else {
                            withAnimation(settling) { swipe = 0 }
                        }
                    }
            )
            .accessibilityHidden(true)
    }

    /// How far a drag has moved the level, as a fraction of the width.
    private func moved(_ value: DragGesture.Value) -> CGFloat {
        let from = grab?.start == value.startLocation ? grab?.distance ?? 0 : value.translation.width
        return min(max((value.translation.width - from) / width, 0), 1)
    }
}

/// A view a link pushed, and who it is while it is on the stack.
struct NavigationPushed: Identifiable {
    var id: Int
    var view: AnyView
    /// The value of the stack's path it shows, nil for a view a link pushed itself.
    var value: AnyHashable?
    /// Slid in (false the update it is pushed in, when it slides in after).
    var arrived = true
    /// Popped, and sliding out: it leaves the stack once it has.
    var leaving = false

    @MainActor
    private static var nextID = 0

    /// How a push and a pop slide: the pushed level, and the one under it, which it covers. The
    /// oracle's navigation controller moves both on one critically damped spring: its animations'
    /// stiffness 1000 and mass 3 (a response of 2π·√(3/1000) = 0.344 s), and the levels' positions
    /// sampled each frame fit that spring within 0.6 % (motu's NavigationMotionProbe, capture
    /// 50736231446: response 0.341 to 0.340, damping 1.000, push and pop alike).
    static let slide = Animation.spring(response: 2 * .pi * (3.0 / 1000).squareRoot(), dampingFraction: 1)

    /// How a lifted back swipe finishes, popped or going back alike: the level goes from where the finger
    /// left it to the edge it settles at, the one under it following, on a critically damped spring whose
    /// response is the time the finger's speed would take over what remains, 0.238 s at most. The oracle's
    /// levels, sampled each frame after XCTest's finger (motu's BackSwipeProbe, capture 50951040719):
    /// lifted at 150 to 200 points a second, wherever and whichever way it settles, they fit 0.236 to
    /// 0.240 s; 99 points from the trailing edge at 800, 0.124 s (99 / 800 = 0.123; captures 50898057112 and
    /// 50921653622 too: 0.125 to 0.131); 62 points from the leading edge at 300, 0.190 s (0.207). Not
    /// matched: a flick at 1500 points a second lifted at 80 fits 0.164 s, and this gives 0.238.
    static func settling(remaining: CGFloat, speed: CGFloat) -> Animation {
        .spring(response: settlingResponse(remaining: remaining, speed: speed), dampingFraction: 1)
    }

    static func settlingResponse(remaining: CGFloat, speed: CGFloat) -> Double {
        guard speed > 0 else { return slowestResponse }
        // At least a few frames: a finger lifted on the edge itself has nowhere to go.
        return min(max(Double(remaining / speed), 0.05), slowestResponse)
    }

    private static let slowestResponse = 0.238

    /// What to call when each pushed view is popped (a bound link's `isActive` set back to false).
    @MainActor
    private static var onPop: [Int: @MainActor () -> Void] = [:]

    @MainActor
    @discardableResult
    static func push(
        _ view: AnyView,
        value: AnyHashable? = nil,
        on stack: Binding<[NavigationPushed]>,
        animated: Bool = true,
        onPop popped: (@MainActor () -> Void)? = nil
    ) -> Int {
        nextID += 1
        let id = nextID
        if animated {
            // In at the trailing edge, then slid in: a change of its own, so the level and its bar move
            // from there (a view inserted with its final state has nothing to move from).
            var still = Transaction(animation: nil)
            still.disablesAnimations = true
            withTransaction(still) { stack.wrappedValue.append(NavigationPushed(id: id, view: view, value: value, arrived: false)) }
            Update.enqueueAction(reason: nil) {
                withAnimation(slide) {
                    if let index = stack.wrappedValue.firstIndex(where: { $0.id == id }) {
                        stack.wrappedValue[index].arrived = true
                    }
                }
            }
        } else {
            var still = Transaction(animation: nil)
            still.disablesAnimations = true
            withTransaction(still) { stack.wrappedValue.append(NavigationPushed(id: id, view: view, value: value)) }
        }
        _HeadlessNavigation.pops.append((id, { pop(id, from: stack) }))
        onPop[id] = popped
        return id
    }

    /// Pops `id` and what was pushed over it. A back swipe's pop goes on from where the finger left
    /// the level: it keeps that shift and slides out the rest of the width, on the `settling` spring, as
    /// the level under it is uncovered.
    @MainActor
    static func pop(_ id: Int, from stack: Binding<[NavigationPushed]>, swiped: Binding<CGFloat>? = nil, settling: Animation? = nil) {
        guard let index = stack.wrappedValue.firstIndex(where: { $0.id == id && !$0.leaving }) else { return }
        let gone = stack.wrappedValue[index...].map(\.id)
        withAnimation(settling ?? slide, completionCriteria: .logicallyComplete) {
            for popped in index ..< stack.wrappedValue.count { stack.wrappedValue[popped].leaving = true }
            swiped?.wrappedValue = 0
        } completion: {
            stack.wrappedValue.removeAll { gone.contains($0.id) }
        }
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
    /// Shows a pushed view as who pushed it now makes it.
    var replace: @MainActor (Int, AnyView) -> Void
    /// Appends a value to the stack's path: a value link's action.
    var append: @MainActor (NavigationPath.Element) -> Void

    init(
        push: @escaping @MainActor (AnyView, Bool, (@MainActor () -> Void)?) -> Int,
        pop: @escaping @MainActor (Int) -> Void,
        replace: @escaping @MainActor (Int, AnyView) -> Void = { _, _ in },
        append: @escaping @MainActor (NavigationPath.Element) -> Void = { _ in }
    ) {
        self.push = push
        self.pop = pop
        self.replace = replace
        self.append = append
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

/// A level's title, and how it is displayed: as it says, or as the level under it (nil: a root that does not say).
private struct NavigationLevelTitle: Equatable {
    var title: Text?
    var mode: ToolbarTitleDisplayMode.Role?
}

/// Each level's title, by its depth in the stack.
private struct NavigationLevelTitlesKey: PreferenceKey {
    static var defaultValue: [Int: NavigationLevelTitle] { [:] }

    static func reduce(value: inout [Int: NavigationLevelTitle], nextValue: () -> [Int: NavigationLevelTitle]) {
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
    /// How far it is covered (1 under another level, 0 on top; between, while a back swipe uncovers it).
    var cover: CGFloat
    /// The stack's width, which a covered level moves 30 % of.
    var width: CGFloat
    /// Whether its bar is going rather than coming, as it moves (NavigationBarTransit).
    var isBarLeaving: Bool
    var back: NavigationBack?
    /// How the level under it displays its title: a pushed one that does not say does the same (`.automatic`'s
    /// documentation; motu's recording of CoronaVirusTracker, run 51463261083).
    var inheritedMode: ToolbarTitleDisplayMode.Role?

    @State
    private var title: NavigationTitleStorage?

    @State
    private var toolbar: ToolbarStorage?

    @State
    private var barAppearance: [ToolbarPlacement.Role: ToolbarAppearanceConfiguration] = [:]

    @State
    private var search: NavigationSearchField?

    @Environment(\.navigationSearchAround)
    private var searchAround

    @Environment(\.isInNavigationLevel)
    private var isInAnotherLevel

    @Environment(\.navigationBackAround)
    private var backAround

    @State
    private var isBackHidden = false

    /// A stack in the level shows its bar (a split view's detail).
    @State
    private var isBarTaken = false

    private var mode: ToolbarTitleDisplayMode.Role? {
        guard let role = title?.titleMode?.role, role != .automatic else { return inheritedMode }
        return role
    }

    var body: some View {
        // Each level is edited on its own: its bar's edit button and its list share the mode.
        level.modifier(EditModeScopeModifier(isActive: true))
    }

    /// The line under the title (`navigationSubtitle(_:)`).
    @State
    private var subtitle: Text?

    private var level: some View {
        GeometryReader { given in level(over: given.safeAreaInsets.bottom).ignoresSafeArea() }
        .onPreferenceChange(NavigationTitleKey.self) { title = $0 }
        .onPreferenceChange(ToolbarKey.self) { toolbar = $0 }
        .onPreferenceChange(NavigationBarAppearanceKey.self) { barAppearance = $0 }
        .onPreferenceChange(NavigationSearchKey.self) { search = $0 }
        .onPreferenceChange(NavigationSubtitleKey.self) { subtitle = $0 }
        .transformPreference(NavigationSubtitleKey.self) { $0 = nil }
        .onPreferenceChange(NavigationBackButtonHiddenKey.self) { isBackHidden = $0 }
        .onPreferenceChange(NavigationBarTakenKey.self) { isBarTaken = $0 }
        .transformPreference(NavigationBarTakenKey.self) { $0 = false }
        // What the level asked of its bar stays with it.
        .transformPreference(NavigationTitleKey.self) { $0 = nil }
        .transformPreference(ToolbarKey.self) { $0 = ToolbarKey.defaultValue }
        .transformPreference(NavigationBarAppearanceKey.self) { $0 = NavigationBarAppearanceKey.defaultValue }
        .transformPreference(NavigationSearchKey.self) { $0 = NavigationSearchKey.defaultValue }
        .transformPreference(NavigationBackButtonHiddenKey.self) { $0 = false }
        .preference(key: NavigationLevelTitlesKey.self, value: [depth: NavigationLevelTitle(title: title?.title, mode: mode)])
        // Covered, a level moves toward the leading edge by 30 % of its width, as the oracle's does
        // (NavigationMotionProbe, capture 50736231446: the root's marker moves 121 points on a
        // 402-point screen, on the pushed level's spring), and back once it is uncovered.
        .modifier(NavigationLevelShift(fraction: -0.3 * cover, width: width))
        .modifier(NavigationDimming(cover: cover))
        .opacity(isShown ? 1 : 0)
        .allowsHitTesting(isTop)
        .accessibilityHidden(!isTop)
        .environment(\.isInCoveredLevel, !isTop)
    }

    /// The level, over a safe area it was given at its bottom: a tab bar's, besides the window's.
    private func level(over bottom: CGFloat) -> some View {
        GeometryReader { proxy in
            let root = content.transformEnvironment(\.self) { environment in
                environment.isNavigationSplitDetail = false
                // In a navigation the tint around is the accent colour too (motu's Tints, ios-apps run 53032234026).
                if let tint = environment.tintColor { environment.accentColor = tint }
                environment.navigationBackAround = back
                // A pushed view is presented: dismissing it pops it.
                guard let back else { return }
                let pop = back.action
                environment.dismiss = DismissAction { MainActor.assumeIsolated { pop() } }
                environment.isPresented = true
                environment.presentationMode = Binding(
                    get: { PresentationMode(isPresented: true) },
                    set: { mode in if !mode.isPresented { MainActor.assumeIsolated { pop() } } }
                )
            }
            // Written as a value, which stays equal: an environment made anew at each pass has the content ask for
            // another pass.
            .environment(\.isInNavigationLevel, true)
            NavigationScrolled { scrolled, isFollowed, barScroll in
                NavigationStackLayout(
                    root: root,
                    title: title,
                    mode: mode,
                    items: NavigationBarItems(toolbar),
                    back: isBackHidden ? nil : back,
                    appearance: barAppearance[.navigationBar],
                    isBarHidden: isBarTaken || barAppearance[.navigationBar]?.visibility == .hidden,
                    search: (search ?? (back == nil && !isInAnotherLevel ? searchAround : nil)).flatMap { $0.isInDrawer ? $0 : nil },
                    subtitle: subtitle,
                    isPushed: back != nil || (isInAnotherLevel && backAround != nil),
                    isFollowed: isFollowed,
                    isBarLeaving: isBarLeaving,
                    frame: proxy.frame(in: .global),
                    safeArea: proxy.safeAreaInsets,
                    givenBottom: bottom,
                    barScroll: barScroll,
                    scrolled: scrolled
                )
            }
        }
    }
}

/// Whether a pushed view hides its back button (`navigationBarBackButtonHidden(_:)`).
struct NavigationBackButtonHiddenKey: PreferenceKey {
    static var defaultValue: Bool { false }

    static func reduce(value: inout Bool, nextValue: () -> Bool) {
        value = value || nextValue()
    }
}

extension NavigationStack {
    /// One view, whatever its body is made of: what holds it does not read it before it shows it.
    nonisolated public static func _makeViewList(view: _GraphValue<Self>, inputs: _ViewListInputs) -> _ViewListOutputs {
        .unaryViewList(view: view, inputs: inputs)
    }

    nonisolated public static func _viewListCount(inputs: _ViewListCountInputs) -> Int? { 1 }
}

@available(*, unavailable)
extension NavigationStack: Sendable {}

/// Keeps how far a level's content is scrolled, as its scroll view tells it, apart from the level: a
/// finger's every move changes this and what is under it alone.
private struct NavigationScrolled<Content: View>: View {
    @ViewBuilder
    var content: (CGFloat, Bool, BarScroll) -> Content

    @State
    private var scrolled: CGFloat = 0

    /// Whether a scroll view tells it where it is.
    @State
    private var isFollowed = false

    @State
    private var barScroll = BarScroll()

    var body: some View {
        let told = $scrolled, followed = $isFollowed
        barScroll.moved = {
            if told.wrappedValue != $0 { told.wrappedValue = $0 }
            if !followed.wrappedValue { followed.wrappedValue = true }
        }
        return content(scrolled, isFollowed, barScroll)
    }
}

/// What a level shows: one view as it is, several one under the other (SwiftLift's home, run 51857508525).
private struct NavigationRootLayout: Layout {
    var page: NavigationPageRoot
    private static var column: VStackLayout { VStackLayout() }

    func makeCache(subviews: Subviews) -> VStackLayout.Cache { Self.column.makeCache(subviews: subviews) }
    func updateCache(_ cache: inout VStackLayout.Cache, subviews: Subviews) { Self.column.updateCache(&cache, subviews: subviews) }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout VStackLayout.Cache) -> CGSize {
        if subviews.count == 1 { return subviews[0].sizeThatFits(proposal) }
        return Self.column.sizeThatFits(proposal: proposal, subviews: subviews, cache: &cache)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout VStackLayout.Cache) {
        page.isOneView = subviews.count == 1
        if subviews.count == 1 { return subviews[0].place(at: bounds.origin, proposal: proposal) }
        Self.column.placeSubviews(in: bounds, proposal: proposal, subviews: subviews, cache: &cache)
    }
}

/// The stack laid out in its window: where the bar is, and what it leaves the root.
///
/// Scrolled, the content takes the large title's height first, point for point, its title clipped where
/// the bar's 44 points end; then the title is inline, and the bar draws its background over what goes on
/// under it (the oracle, motu's ScrollEdgeProbe, capture 51113133664: a bar of 100⅓ points, blurred, its
/// title in the middle, a line under it).
private struct NavigationStackLayout<Root: View>: View, Animatable {
    @State private var pageRoot = NavigationPageRoot()
    var root: Root
    var title: NavigationTitleStorage?
    /// How the title is displayed (nil: large).
    var mode: ToolbarTitleDisplayMode.Role?
    var items: NavigationBarItems
    /// The back button of a pushed level.
    var back: NavigationBack?
    /// What the page asks of the bar's look.
    var appearance: ToolbarAppearanceConfiguration?
    /// Whether the navigation bar is hidden (`toolbar(.hidden, for: .navigationBar)`: the oracle,
    /// capture 50331892333, lays the root out as with no bar, and draws no title).
    var isBarHidden: Bool
    /// The search field in the bar's drawer.
    var search: NavigationSearchField?
    /// The line under the title.
    var subtitle: Text?
    /// Whether the level was pushed, itself or the page its stack is in; whether a scroll view moves its bar.
    var isPushed = false
    var isFollowed = false
    /// Whether the bar is going rather than coming, as its level moves.
    var isBarLeaving: Bool
    /// The stack's frame in the window.
    var frame: CGRect
    /// The safe area the stack was given, for a window the renderer does not describe.
    var safeArea: EdgeInsets
    /// The bottom safe area around it: a tab bar's.
    var givenBottom: CGFloat
    /// How the content's scroll view tells the bar where it is, and how far it is scrolled.
    var barScroll: BarScroll
    var scrolled: CGFloat

    var animatableData: CGFloat {
        get { scrolled }
        set { scrolled = newValue }
    }

    @Environment(\._headlessWindow)
    private var window

    /// How far the level's motion has moved it: the bar stays, and comes or goes (NavigationBarTransit).
    @Environment(\.navigationLevelShift)
    private var shift

    @Environment(\.isInPageSheet)
    private var isInPageSheet

    /// What the page the stack is in keeps clear of its own bars.
    @Environment(\.navigationSpan)
    private var spanAround

    @Environment(\.tabBarTop)
    private var tabBarTop

    @Environment(\.headlessKeyboard)
    private var keyboard

    /// Whether the search field is edited, or was and the search is not cancelled: it is in the title's place then
    /// (motu's recording of its own questions, run 51532585461).
    @State
    private var isSearching = false

    @State
    private var isEditingSearch = false

    /// Whether a pushed page's content was pulled down, which brings its search field out.
    @State
    private var isSearchPulledOut = false

    /// Whether the content was pulled down under a title that its rows say. Until then that title is inline, as if its
    /// large one were scrolled away already, whatever mode it asks for: the rows say it once the list is shown (motu's
    /// Fourteenths, ios-apps run 53202176428: a list's first row at 100.33, at 152.33 once scrolled and brought back; from
    /// the rows of a stack, or of a list under a text, the title is large at once).
    @State
    private var isRowsTitleOut = false

    @State
    private var dismissal = DismissSearchAction.Search()

    private func search(_ isOn: Bool) {
        if isOn != isSearching {
            withAnimation(.easeInOut(duration: 0.3)) { isSearching = isOn }
            search?.present(isOn)
        }
        isEditingSearch = isOn
        if !isOn { search?.binding.wrappedValue = "" }
    }

    var body: some View {
        // A pushed page's search field is above its content, seen once that is pulled down; a root's is there at once
        // (motu's recordings of CatCodes and flight-log, ios-apps run 52839443848).
        let isSearchAway = isPushed && isFollowed && !isSearching && !isSearchPulledOut && search?.isPulledOut == true
        // It goes with the first of what is scrolled, before a large title does (flight-log's second screen, the same run),
        // unless it is always shown.
        let drawerAway = _HeadlessLook.isGlass && search?.isBelow == true && tabBarTop == nil || isSearchAway || isSearching || !isFollowed || search?.isPulledOut != true ? 0 : min(max(scrolled, 0), NavigationBar.drawerHeight)
        // iOS 26's is at the page's end, but for one asked for in the bar's drawer, and one in a tab.
        let isSearchBelow = _HeadlessLook.isGlass && search?.isBelow == true && tabBarTop == nil
        let field = isSearchBelow || isSearchAway || drawerAway >= NavigationBar.drawerHeight ? nil : search
        let window = window ?? _HeadlessWindow(
            size: CGSize(width: frame.maxX, height: frame.maxY + safeArea.bottom),
            safeArea: EdgeInsets(top: frame.minY + safeArea.top, leading: 0, bottom: safeArea.bottom, trailing: 0),
            statusBarHeight: frame.minY + safeArea.top
        )
        // An empty title said to be inline is none (TwitterCloneSwiftUI's `navigationBarTitle("", displayMode: .inline)`,
        // motu's ios-apps run 52720735771: its list begins where the status bar ends).
        // (iOS 26: nor is any other empty one, PatsApp, ios-apps-26 run 53273717246.)
        let isEmptyTitle = (mode == .inline || _HeadlessLook.isGlass) && title?.title?._resolveText(in: EnvironmentValues()).isEmpty == true
        let titleText = isEmptyTitle ? nil : title?.title
        // A title, or a principal item in its place, keeps the large title's band (the oracle,
        // capture 50331892333: ToolbarItemPlacement.principal with no title, a 96-point bar).
        let isLarge = (titleText != nil || !items.principal.isEmpty)
            && mode != .inline && !isSearching
        // The bar begins where the status bar ends (the oracle: at 56.33 in the window, whether the
        // stack fills the screen or begins lower on it), or at the stack's top below it.
        let barTop = max(0, _HeadlessLook.pick(window.statusBarHeight, glass: window.safeArea.top) - frame.minY)
        let hasBar = !isBarHidden && (titleText != nil || !items.isEmpty || (!isSearchAway && !isSearchBelow && search != nil) || back != nil)
        let largeHeight = !isLarge ? 0 : mode == .inlineLarge ? NavigationBar.inlineLargeHeight : NavigationBar.largeTitleHeight
        let itemsHeight = isInPageSheet ? NavigationBar.sheetBarHeight : NavigationBar.barHeight
        let isRowsTitleIn = isLarge && title?.isFromRows == true && !isRowsTitleOut
        // What the content's scrolling has taken, and all that is away.
        let taken = hasBar && !isRowsTitleIn ? min(max(scrolled - drawerAway, 0), largeHeight) : 0
        let collapse = hasBar && isRowsTitleIn ? largeHeight : taken
        let barHeight = (isSearching ? 0 : itemsHeight) + largeHeight - collapse
            + (field != nil ? NavigationBar.drawerHeight - drawerAway : 0)
        let hasBottomBar = !items.bottom.isEmpty || isSearchBelow
        // Without a bar of its own, a stack in another's page keeps clear of that one's (Geocache-ios-project's "Sign Up",
        // motu's ios-apps run 52938910073: its middle 18⅔ lower than between the window's safe areas).
        let top = hasBar ? barTop + barHeight : max(0, window.safeArea.top - frame.minY, (spanAround?.lowerBound ?? 0) - frame.minY)
        let safeBottom = max(0, frame.maxY - (window.size.height - window.safeArea.bottom))
        // A tab bar under the stack is safe area it was given; so is the keyboard, which goes over the bars.
        // (A stack larger than the tabs it is in reaches past their bar: Sismanoglou.)
        let givenBottom = keyboard.height > 0 ? keyboard.containerBottom
            : givenBottom > 0 ? max(givenBottom, tabBarTop.map { frame.maxY - $0 } ?? 0) : givenBottom
        let bottom = max(safeBottom, givenBottom) + (hasBottomBar ? _HeadlessLook.pick(BottomBar.height, glass: GlassBar.bottomRoom) : 0)
        let _: Void = barScroll.titleHeight = hasBar && !isRowsTitleIn ? largeHeight : 0
        NavigationRootLayout(page: pageRoot) { root.modifier(IsInNoStack()) }
            .environment(\.navigationPageRoot, pageRoot)
            .environment(\.navigationBarScroll, hasBar ? barScroll : nil)
            .environment(\.navigationBarCollapse, taken + drawerAway)
            .environment(\.isUnderLargeTitle, hasBar && (isLarge || isSearching && !isSearchBelow))
            .environment(\.isInNavigationPage, true)
            .environment(\.navigationSpan, frame.minY + top ... max(frame.minY + top, frame.maxY - bottom))
            .environment(\.isSearching, isSearching)
            .environment(\.dismissSearch, DismissSearchAction(search: dismissal))
            .onAppear { dismissal.dismiss = { search(false) } }
            .onChange(of: search?.isPresented, initial: true) { _, isPresented in
                if let isPresented, isPresented != isSearching { search(isPresented) }
            }
            .environment(\.containerRelativeSize, CGSize(width: frame.width, height: frame.height - top - taken - drawerAway - bottom))
            // What does not fit the room is in the middle of it (Geocache-ios-project's "Sign Up" over the keyboard, motu's
            // ios-apps run 52938910073: as far above it as below).
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
            .modifier(KeyboardOverBars(bottom: bottom, below: window.size.height - frame.maxY))
            // The bars are safe area: the content keeps clear of them, and what ignores the safe
            // area (a list's background, a colour behind the screen) goes on under them. As padding
            // does, they add to the size the content asks for.
            .safeAreaPadding(EdgeInsets(top: top, leading: 0, bottom: bottom, trailing: 0))
            .accessibilityElement(children: .contain)
            .frame(width: frame.width, height: frame.height, alignment: .top)
            // Nothing of a page is seen past its stack, a narrow one's sides included (the same run: a colour wider than a
            // stack padded by 40; SSSwiftUISideMenu's list, run 53151145279).
            .clipped()
            // Over the page, not beside it: a button of the bar has its page's environment, so the page's place must not wait
            // for how the bar is laid out (motu's Thirteenths, run 53131643053: tabs with buttons of their own).
            .overlay(alignment: .top) {
                ZStack(alignment: .top) {
                    if hasBar {
                        let arrival = NavigationBarTransit.arrival(shift: shift, width: frame.width, leaving: isBarLeaving)
                        let isAtEdge = scrolled <= (isRowsTitleIn ? 0 : largeHeight) + drawerAway
                        BarFill(asked: appearance, isCovered: !isAtEdge, look: _HeadlessNavigationBar.look(isAtEdge).background, edge: .bottom)
                            .frame(height: barTop + barHeight + _HeadlessLook.pick(0, glass: 12))
                            .opacity(arrival)
                            .modifier(NavigationLevelTranslation(dx: -shift))
                        NavigationBar(
                            title: isSearching ? nil : titleText, isLarge: isLarge, isInlineLarge: mode == .inlineLarge,
                            items: isSearching ? NavigationBarItems(ToolbarStorage()) : items, back: isSearching ? nil : back,
                            search: field, searching: field == nil ? nil : NavigationSearching(isOn: isSearching, isEditing: Binding(
                                get: { isEditingSearch },
                                set: { if $0 { search(true) } else { isEditingSearch = false } }
                            ), cancel: { search(false) }),
                            barHeight: isSearching ? 0 : itemsHeight, titleAway: shift > 0 ? 1 - arrival : 0, width: frame.width, subtitle: subtitle, collapse: collapse, drawerAway: drawerAway
                        )
                        // However wide its items are, the bar is its stack's width, and does not widen the page.
                        .frame(width: frame.width)
                        .environmentScheme(BarFill.scheme(appearance, isCovered: !isAtEdge))
                        .opacity(arrival)
                        .padding(.top, barTop)
                        .accessibilityElement(children: .contain)
                        .modifier(NavigationLevelTranslation(dx: -shift))
                    }
                    if hasBottomBar, _HeadlessLook.isGlass {
                        let end = max(safeBottom, givenBottom)
                        GlassBottomBar(items: items.bottom, search: isSearchBelow ? search : nil, searching: !isSearchBelow ? nil : NavigationSearching(isOn: isSearching, isEditing: Binding(
                            get: { isEditingSearch },
                            set: { if $0 { search(true) } else { isEditingSearch = false } }
                        ), cancel: { search(false) }))
                        // 12 over the keyboard.
                        .padding(.bottom, keyboard.height > 0 ? keyboard.height - (window.size.height - frame.maxY) + 12 : max(0, end - GlassBar.bottomOverlap))
                        .background(alignment: .bottom) { GlassEdge(edge: .bottom).frame(height: end + GlassBar.bottomRoom + 16) }
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .accessibilityElement(children: .contain)
                    } else if hasBottomBar {
                        BottomBar(items: items.bottom, areApart: !items.isBottomGrouped)
                            .padding(.bottom, max(safeBottom, givenBottom))
                            .frame(maxHeight: .infinity, alignment: .bottom)
                            .accessibilityElement(children: .contain)
                    }
                }
                .frame(width: frame.width, height: frame.height, alignment: .top)
            }
            .onChange(of: isPushed && scrolled < -1) { _, isPulled in if isPulled { isSearchPulledOut = true } }
            .onChange(of: isRowsTitleIn && scrolled < -1) { _, isPulled in if isPulled { isRowsTitleOut = true } }
    }
}

/// What is behind a stack's root: a navigation controller's view has the system background, which is seen where a page
/// is made dark by hand in a light window (motu's Rooms, run 52217632897: black, where a view that is in no stack
/// leaves the window's white).
private struct NavigationRootBackground: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content.background { if scheme == .dark { Rectangle().fill(.background).ignoresSafeArea() } }
    }
}

// MARK: - NavigationBackButton

/// The back button a pushed level's bar leads with: a chevron, then the title of the level under it,
/// or "Back" when it has none, in the accent colour. It is the bar's height, from its edge, its title 31 in
/// (motu's recordings of six apps, run 51463261083: "Weather" at 0, 56.33, 94.67 × 44; the chevron drawn
/// from 9.7 to 20.5, 19 tall).
struct NavigationBackButton: View {
    var back: NavigationBack

    var body: some View {
        Button(action: { back.action() }) {
            // As much as the bar's title leaves room for: the level's title, else "Back", else the chevron
            // alone (UINavigationItem.backButtonTitle's documentation).
            ViewThatFits(in: .horizontal) {
                look(back.title ?? Text("Back"))
                look(Text("Back"))
                look(nil)
            }
        }
        .accessibilityLabel(back.title ?? Text("Back"))
    }

    static let titleLeading: CGFloat = 31

    private func look(_ title: Text?) -> some View {
        HStack(spacing: 0) {
            Image(systemName: "chevron.backward").fontWeight(.semibold).imageScale(.large)
                .accessibilityHidden(title != nil)  // the oracle reads a back button by its title
                .padding(.leading, 8)
                .frame(width: Self.titleLeading, alignment: .leading)
            if let title {
                title.lineLimit(1).fixedSize()
            }
        }
        .frame(height: NavigationBar.barHeight)
        .contentShape(Rectangle())
    }
}

/// Gives the back button what is left between the bar's leading edge and the title in its middle.
private struct NavigationBackRoom: Layout {
    /// The bar's margin: the button begins at its edge, and `width` is what is from there to the other margin.
    var margin: CGFloat
    /// What the items after it take (CatCodes, run 52839443848: "Back", not "HTTP Codes", before a symbol).
    var taken: CGFloat = 0
    /// How far the button is at least from the title (motu's recording of cwc_swiftui-views-specialist, ios-apps run
    /// 53223790130: "Screens", 93 wide, is "Back" where the title begins at 96.7).
    static let gap: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let button = subviews.first else { return .zero }
        return button.sizeThatFits(ProposedViewSize(width: room(proposal, subviews), height: proposal.height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for subview in subviews {
            subview.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
        }
    }

    private func room(_ proposal: ProposedViewSize, _ subviews: Subviews) -> CGFloat? {
        guard let width = proposal.width, width.isFinite else { return nil }
        guard subviews.count > 1 else { return width }
        let title = subviews[1].sizeThatFits(.unspecified).width
        return max(0, (width + margin - title) / 2 - Self.gap - taken)
    }
}

/// The items at an edge of the bar: as wide as they are, not as they could be (motu's recording of Racoon-Account-Book,
/// run 51936490132: a date picker, 152.67 wide at the bar's leading edge), and no wider than what is left.
private struct NavigationItemsRoom: Layout {
    private func offer(_ proposal: ProposedViewSize, _ row: LayoutSubview) -> ProposedViewSize {
        let own = ProposedViewSize(width: nil, height: proposal.height)
        return row.sizeThatFits(proposal).width < row.sizeThatFits(own).width ? proposal : own
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews.first.map { $0.sizeThatFits(offer(proposal, $0)) } ?? .zero
    }

    // As it was measured: at exactly its own width the row would share that out among its items anew.
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first.map { $0.place(at: bounds.origin, proposal: offer(proposal, $0)) }
    }
}

// MARK: - NavigationBar

/// What an app that has UIKit says of every navigation bar (`UINavigationBar.appearance()`), told by its host.
@_spi(Headless)
@MainActor
public enum _HeadlessNavigationBar {
    public struct Look {
        public var titleColor: Color?
        public var largeTitleColor: Color?
        public var titleFont: Font?
        public var largeTitleFont: Font?
        /// The bar's own background, in place of what is drawn while content is under it.
        public var background: Color?

        public init(titleColor: Color? = nil, largeTitleColor: Color? = nil, titleFont: Font? = nil, largeTitleFont: Font? = nil, background: Color? = nil) {
            self.titleColor = titleColor
            self.largeTitleColor = largeTitleColor
            self.titleFont = titleFont
            self.largeTitleFont = largeTitleFont
            self.background = background
        }
    }

    /// The look at the scroll edge (true), or with content under the bar.
    public static var look: @MainActor (_ isAtScrollEdge: Bool) -> Look = { _ in Look() }
}

/// The bar at rest, as the scroll edge draws it: no background; its items in its 44 points, the
/// leading ones 16 from the leading edge, the trailing ones 16 from the trailing edge, in the middle
/// of the bar's height (the oracle); the title. Large, the title is below the 44 points, 16 from the
/// leading edge; inline, it is in the middle of the bar.
struct NavigationBar: View {
    @Environment(\.layoutDirection)
    private var layoutDirection
    @Environment(\.isInPageSheet)
    private var isInPageSheet
    var title: Text?
    var isLarge: Bool
    /// Whether the large title is in the bar beside its items, not under them.
    var isInlineLarge = false
    var items: NavigationBarItems
    var back: NavigationBack?
    var search: NavigationSearchField?
    var searching: NavigationSearching?
    /// The height of what is over a large title.
    var barHeight: CGFloat = Self.barHeight
    /// How far an inline title still is from where it rests, as its level is pushed or popped
    /// (NavigationBarTransit); the bar's width.
    var titleAway: CGFloat = 0
    var width: CGFloat = 0
    /// The line under the title.
    var subtitle: Text?
    /// How much of the large title's height the scrolled content has taken: all of it, the title is inline.
    var collapse: CGFloat = 0
    /// How much of the search field's band is scrolled away.
    var drawerAway: CGFloat = 0
    /// How wide the items at the bar's leading edge are.
    @State
    private var itemsWidth: CGFloat = 0
    /// How wide what is in the bar's middle in the title's place is.
    @State
    private var principalWidth: CGFloat = 0

    /// Whether the items leave no room for a title between them: it is not shown (motu's recording of PostDemo, run
    /// 51474481705, whose leading item is as wide as the screen).
    private var isTitleCrowdedOut: Bool { width > 0 && itemsWidth >= width - 2 * Self.margin }

    /// iOS 26's is 54, its glass in the first 44 (motu's TwentySix).
    static var barHeight: CGFloat { _HeadlessLook.pick(44, glass: 54) }
    /// The same in a page sheet (motu's recordings of Weather and github-contributions, run 51463261083: a bar
    /// at 72, 56 tall, its items and inline title in its middle; 108 with a large title).
    static var sheetBarHeight: CGFloat { _HeadlessLook.pick(56, glass: 70) }
    /// What an inline large title adds to the bar's height, and where it is in the bar
    /// (github-contributions: a bar at 56.33, 62 tall, the title's label at 70).
    static let inlineLargeHeight: CGFloat = 18
    static let inlineLargeTop: CGFloat = 13
    /// The drawer under the bar that holds a search field (the oracle, capture 50331892333:
    /// SearchFieldPlacement.navigationBarDrawer, a 52-point band under the 44).
    /// (iOS 26: 60, its field 44: barcode-stash and music-apple-app, ios-apps-26 run 53273717246.)
    static var drawerHeight: CGFloat { _HeadlessLook.pick(52, glass: 60) }
    static let largeTitleHeight: CGFloat = 52
    /// The large title's top in its 52 points (the oracle: its label at 3).
    static var largeTitleTop: CGFloat { _HeadlessLook.pick(3, glass: 3 + 2.0 / 3) }
    /// How far the bar's items are from its edges.
    static let margin: CGFloat = 16

    var body: some View {
        let largeHeight = isLarge ? (isInlineLarge ? Self.inlineLargeHeight : Self.largeTitleHeight) - collapse : 0
        ZStack(alignment: .topLeading) {
            Color.clear.frame(height: barHeight + largeHeight)
            if let title, largeHeight > 0, isInlineLarge {
                largeTitle(title)
                    .padding(.top, Self.inlineLargeTop - collapse)
            } else if let title, largeHeight > 0 {
                if collapse > 0 {
                    // Going up under the bar's 44 points, which cut it.
                    largeTitle(title)
                        .padding(.top, Self.largeTitleTop - collapse)
                        .frame(height: largeHeight, alignment: .top)
                        .clipped()
                        .padding(.top, barHeight)
                } else {
                    largeTitle(title)
                        .padding(.top, barHeight + Self.largeTitleTop)
                }
            } else if _HeadlessLook.isGlass {
                // With the items, in the middle of what they leave.
                EmptyView()
            } else if let title, items.principal.isEmpty, items.titleMenu == nil, !isTitleCrowdedOut {
                (_HeadlessNavigationBar.look(false).titleColor.map { title.foregroundColor($0) } ?? title)
                    .font(_HeadlessNavigationBar.look(false).titleFont ?? .headline)
                    .lineLimit(1)
                    .modifier(NavigationInlineTitleArrival(away: titleAway, barWidth: width))
                    .frame(maxWidth: .infinity)
                    .frame(height: barHeight)
                    .accessibilityAddTraits(.isHeader)
            }
            if let menu = items.titleMenu, largeHeight == 0, items.principal.isEmpty, let title {
                // Over the title, which opens it.
                menu.view
                    .environment(\.titleOfMenu, title)
                    .frame(maxWidth: .infinity)
                    .frame(height: barHeight)
            }
            if _HeadlessLook.isGlass {
                glassRow(largeHeight: largeHeight)
            }
            if !items.principal.isEmpty, !_HeadlessLook.isGlass {
                row(items.principal, at: nil)
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { principalWidth = $0 }
                    .frame(maxWidth: .infinity)
                    .frame(height: barHeight)
            }
            if !_HeadlessLook.isGlass, !items.leading.isEmpty || !items.trailing.isEmpty || back != nil {
                HStack(spacing: 0) {
                    if let back {
                        NavigationBackRoom(margin: Self.margin, taken: items.leading.isEmpty ? 0 : itemsWidth) {
                            NavigationBackButton(back: back)
                            // Measured, not seen: the title in the middle of the bar, a large one's place there too
                            // (motu's run 52244870549: "Data Visualization" is "Back" over "Quick start").
                            // An item in the title's place is what the button makes room for (motu's recording of
                            // cronica, run 52423495380: an empty one, "Home" beside the chevron, whatever the title).
                            if !items.principal.isEmpty {
                                Color.clear.frame(width: principalWidth, height: 0)
                            } else if let title {
                                title.font(.headline).lineLimit(1).hidden()
                            }
                        }
                        .layoutPriority(1)
                        .padding(.leading, -Self.margin)
                    }
                    row(items.leading, at: .leading)
                        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { itemsWidth = $0 }
                    Spacer(minLength: 0)
                    row(items.trailing, at: .trailing)
                }
                .padding(.horizontal, Self.margin)
                .frame(height: barHeight)
            }
            if let search {
                NavigationSearchFieldView(field: search, searching: searching)
                    .padding(.horizontal, Self.margin)
                    .padding(.top, barHeight + largeHeight)
                    .opacity(1 - min(1, drawerAway / (Self.drawerHeight / 2)))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // In a sheet a bar's sides are the device's, not those of the page it is over: a leading item of a page laid out
        // from the right is at the left (motu's recording of Portefeuille, run 53080463807, on an English phone). Under no
        // sheet they are the page's (the oracle's right-to-left ToolbarItemPlacement cases).
        .environment(\.layoutDirection, isInPageSheet ? .leftToRight : layoutDirection)
    }

    /// iOS 26's: the items on their glass, and the title between them.
    private func glassRow(largeHeight: CGFloat) -> some View {
        GlassBarLayout {
            HStack(spacing: GlassBar.spacing) {
                if let back { GlassBackButton(back: back) }
                if !items.leading.isEmpty { GlassBarItems(items: items.leading) }
            }
            ZStack {
                if !items.principal.isEmpty {
                    row(items.principal, at: nil).environment(\.isInGlassBar, true)
                } else if let title, largeHeight == 0 {
                    VStack(spacing: 0) {
                        (_HeadlessNavigationBar.look(false).titleColor.map { title.foregroundColor($0) } ?? title)
                            .font(_HeadlessNavigationBar.look(false).titleFont ?? (subtitle == nil ? .headline : .subheadline.weight(.semibold)))
                            .lineLimit(1)
                            .accessibilityAddTraits(.isHeader)
                        if let subtitle { subtitle.font(.caption2).foregroundStyle(.secondary).lineLimit(1) }
                    }
                    .overlay { items.titleMenu?.view.environment(\.titleOfMenu, title) }
                    .modifier(NavigationInlineTitleArrival(away: titleAway, barWidth: width))
                }
            }
            ZStack { if !items.trailing.isEmpty { GlassBarItems(items: items.trailing) } }
        }
        // A sheet's has more room over it.
        .padding(.top, max(0, barHeight - Self.barHeight))
        .frame(height: max(0, barHeight), alignment: .top)
    }

    private func largeTitle(_ title: Text) -> some View {
        (_HeadlessNavigationBar.look(true).largeTitleColor.map { title.foregroundColor($0) } ?? title)
            .font(_HeadlessNavigationBar.look(true).largeTitleFont ?? .largeTitle.weight(.bold))
            .lineLimit(1)
            .padding(.leading, Self.margin)
            .accessibilityAddTraits(.isHeader)
    }

    /// How far apart a bar's items are (the oracle: ToolbarItemGroup's two texts, 8 apart).
    static let itemSpacing: CGFloat = 8

    /// The items at one of the bar's edges, their symbols at the large scale (the same recordings: a bell and a
    /// gear 25 and 27 wide), or those in its middle.
    @ViewBuilder
    private func row(_ items: [NavigationBarItems.Item], at edge: HorizontalEdge?) -> some View {
        let outermost = edge == .leading ? 0 : items.count - 1
        let row = HStack(spacing: Self.itemSpacing) {
            ForEach(items.indices, id: \.self) { index in
                Group {
                    if items[index].isEmphasized {
                        items[index].view.fontWeight(.semibold)
                    } else {
                        items[index].view
                    }
                }
                .environment(\.layoutDirection, layoutDirection)
                .transformEnvironment(\.barItemPlace) {
                    if let edge { $0 = index == outermost ? .edge(edge) : .inner }
                }
            }
        }
        if edge != nil {
            NavigationItemsRoom { row.imageScale(.large) }
        } else {
            row
        }
    }
}

/// Where in a bar an item is, which decides the room its buttons have.
enum BarItemPlace: Equatable {
    /// The navigation bar's first leading item, or its last trailing one.
    case edge(HorizontalEdge)
    /// Any other item at the navigation bar's edges.
    case inner
    /// An item of the bottom toolbar.
    case bottom
    /// An item of the bar over the keyboard: its buttons have an inner item's room and no space between them, their symbols
    /// at the large scale, but not a bordered button's (motu's recording of KeyboardActions, ios-apps run 53223790130: two
    /// chevrons 40 wide, from 16 and from 56, and a bordered cross 41⅔ wide).
    case keyboard
    /// An item on iOS 26's glass, alone on it or with others, in the navigation bar or the bottom toolbar.
    case glass(isAlone: Bool, isBottom: Bool)
}

/// The room a bar's button has around its label (motu's recording of its app Bars, run 51826904194), whatever makes
/// it, a button, a link or a menu: 4 above and below and 8 at each side, but none on the outer side of the item at the
/// bar's edge ("Edit" 45.33 wide between two others, 37.33 at the edge). One whose label is a `Label`, which shows its
/// icon, is 44 tall, with 11 at each side, and 8 on that outer side, which is in the bar's margin; in the bottom
/// toolbar it has 5 at each side.
struct NavigationBarButtonRoom: ViewModifier {
    static let height: CGFloat = 4
    static let side: CGFloat = 8
    static let iconSide: CGFloat = 11
    static let iconOuterSide: CGFloat = 8
    static let bottomIconSide: CGFloat = 5

    /// Whether the label is a `Label`, where its button does not say it (`EnvironmentValues.isNavigationBarItem`).
    var isIcon: Bool?

    @Environment(\.barItemPlace)
    private var place

    @Environment(\.isNavigationBarItem)
    private var isItem

    func body(content: Content) -> some View {
        let isIcon = isIcon ?? isItem
        content
            .transformEnvironment(\.imageScale) { if place == .keyboard { $0 = .large } }
            .padding(.leading, room(isIcon, at: .leading))
            .padding(.trailing, room(isIcon, at: .trailing))
            .padding(.vertical, place == nil || isIcon || glassHeight != nil ? 0 : Self.height)
            .frame(height: glassHeight ?? (place != nil && isIcon ? NavigationBar.barHeight : nil))
            .modifier(GlassItemWidth(least: glassHeight))
            .contentShape(Rectangle())
    }

    /// An item's height on glass, and the least it is wide.
    private var glassHeight: CGFloat? {
        guard case let .glass(_, isBottom)? = place else { return nil }
        return isBottom ? GlassBar.bottomHeight - 2 * GlassBar.bottomAround : GlassBar.itemHeight
    }

    private func room(_ isIcon: Bool, at side: HorizontalEdge) -> CGFloat {
        switch place {
        case nil: 0
        // (Alone, a symbol's glass is a disc: TwentySix's plus, 36 wide.)
        case let .glass(isAlone, isBottom): isBottom && isIcon || isAlone && isIcon ? 0 : isAlone ? GlassBar.side : GlassBar.innerSide
        case .edge(side): isIcon ? Self.iconOuterSide : 0
        case .bottom where isIcon: Self.bottomIconSide
        default: isIcon ? Self.iconSide : Self.side
        }
    }
}

private struct GlassItemWidth: ViewModifier {
    var least: CGFloat?

    func body(content: Content) -> some View {
        if _HeadlessLook.isGlass { content.frame(minWidth: least) } else { content }
    }
}

/// The outer room of a button that shows an icon, in the bar's margin.
struct NavigationBarButtonMargin: EnvironmentalModifier {
    var isIcon: Bool?

    func resolve(in environment: EnvironmentValues) -> _PaddingLayout {
        let outer = -NavigationBarButtonRoom.iconOuterSide
        guard isIcon ?? environment.isNavigationBarItem, case let .edge(edge)? = environment.barItemPlace else { return _PaddingLayout(insets: EdgeInsets()) }
        return _PaddingLayout(insets: EdgeInsets(top: 0, leading: edge == .leading ? outer : 0, bottom: 0, trailing: edge == .trailing ? outer : 0))
    }
}

private struct BarItemPlaceKey: EnvironmentKey {
    static var defaultValue: BarItemPlace? { nil }
}

private struct IsInPageSheetKey: EnvironmentKey {
    static var defaultValue: Bool { false }
}

extension EnvironmentValues {
    /// Where in a bar the view is an item, nil elsewhere.
    var barItemPlace: BarItemPlace? {
        get { self[BarItemPlaceKey.self] }
        set { self[BarItemPlaceKey.self] = newValue }
    }

    /// Whether the view is in a page sheet, whose navigation bar is taller.
    var isInPageSheet: Bool {
        get { self[IsInPageSheetKey.self] }
        set { self[IsInPageSheetKey.self] = newValue }
    }
}

/// A search field in the bar's drawer, at rest (the oracle, capture 50331892333:
/// SearchFieldPlacement.navigationBarDrawer(displayMode:)): a 36-point field a point into the drawer,
/// on a #767680 12% fill with 10-point continuous corners; the magnifying glass 6 in, the text 31⅓
/// in (empty: its prompt, else "Search"), both in the secondary colour while empty; one search-field
/// element read by the prompt and the text ("Search, Search").
private struct NavigationSearchFieldView: View {
    var field: NavigationSearchField
    var searching: NavigationSearching?

    static var height: CGFloat { _HeadlessLook.pick(36, glass: 44) }
    static let top: CGFloat = 1
    static var iconLeading: CGFloat { _HeadlessLook.pick(6, glass: 11) }
    static var iconWidth: CGFloat { 20 + 1.0 / 3 }
    static var textLeading: CGFloat { _HeadlessLook.pick(31 + 1.0 / 3, glass: 39 + 1.0 / 3) }

    var body: some View {
        let isOn = searching?.isOn == true
        // Searching: the field 8 under the status bar, and "Cancel" 11 after it (run 51532585461: 16, 64.33, 306 × 36;
        // the button's text at 333).
        HStack(spacing: 11) {
            box
            if isOn {
                Button { searching?.cancel() } label: { Text("Cancel").lineLimit(1).fixedSize() }
            }
        }
        .padding(.top, isOn ? 8 : Self.top)
        .frame(height: NavigationBar.drawerHeight, alignment: .top)
    }

    private var box: some View {
        let prompt = field.prompt ?? Text("Search")
        let isEditing = searching?.isEditing ?? .constant(false)
        return ZStack(alignment: .leading) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(_HeadlessLook.isGlass ? .primary : .secondary)
                .frame(width: Self.iconWidth)
                .padding(.leading, Self.iconLeading)
                .accessibilityHidden(true)
            HStack(spacing: 0) {
                if !field.text.isEmpty { Text(verbatim: field.text) }
                #if !canImport(Darwin)
                if isEditing.wrappedValue { HeadlessCaret() }
                #endif
                if field.text.isEmpty { prompt.foregroundStyle(.secondary) }
            }
            .lineLimit(1)
            .padding(.leading, Self.textLeading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: Self.height)
        .background(
            RoundedRectangle(cornerRadius: _HeadlessLook.pick(10, glass: Self.height / 2), style: .continuous)
                .fill(Color(platformSystemName: "tertiarySystemFill")!)
        )
        .contentShape(Rectangle())
        .contentShape(.accessibility, Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(prompt)
        .accessibilityValue(field.text.isEmpty ? prompt : Text(verbatim: field.text))
        .accessibilityAddTraits(.isSearchField)
        .headlessTextInput(field.edit)
        #if !canImport(Darwin)
        .modifier(HeadlessEditing(text: field.binding, isEditing: isEditing, submit: field.submit))
        .transformEnvironment(\.textInputTraits) {
            $0.submitLabel = .search
            $0.submitsText = true
        }
        #endif
        .overlay(alignment: .trailing) {
            if !field.text.isEmpty {
                Button { field.binding.wrappedValue = "" } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(Text("Clear text"))
                    .padding(.trailing, _HeadlessLook.pick(5 + 2.0 / 3, glass: 12))
            }
        }
    }
}

/// The search in a navigation bar: whether it is on, whether its field has the keyboard, and what ends it.
struct NavigationSearching {
    var isOn: Bool
    var isEditing: Binding<Bool>
    var cancel: () -> Void
}

/// The bottom toolbar at rest (the oracle, capture 50331892333: ToolbarItemPlacement.status): 49
/// points at the stack's bottom, no background, its items in the middle of its lower 44 points, a lone one
/// in the middle of its width (the same capture: bottomBar); a `Spacer` among them moves them to its
/// margins (motu's recording of its app Bars, run 51826904194: a first button at 16, a last one's end at 386 of 402,
/// their symbols at the large scale). Several with none among them are together at its start (amazing-recipes, run
/// 52720735771): items said one by one have only their own room between them, and a first symbol's is in the margin
/// (the plus drawn from 18⅔, "Edit" from 53⅓).
struct BottomBar: View {
    var items: [NavigationBarItems.Item]
    /// Whether each is a toolbar item of its own.
    var areApart: Bool
    /// The window's own: a lone item is at its start too (motu's Tenths, ios-apps run 53030289505: "Add" 55 wide from 0).
    var isWindows = false

    static let height: CGFloat = 49
    static let itemsHeight: CGFloat = 44

    var body: some View {
        let areSeveral = items.count > 1 || isWindows
        HStack(spacing: areApart ? 0 : NavigationBar.itemSpacing) {
            ForEach(items.indices, id: \.self) { items[$0].view }
        }
        .imageScale(.large)
        .environment(\.barItemPlace, .bottom)
        .padding(.leading, NavigationBar.margin - (areSeveral && areApart ? NavigationBarButtonRoom.bottomIconSide : 0))
        .padding(.trailing, NavigationBar.margin)
        .frame(maxWidth: .infinity, alignment: areSeveral ? .leading : .center)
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
        /// What iOS 26's toolbars ask: a space instead of a view, or no glass behind it.
        var options: ToolbarCustomizationOptions = []
    }

    var leading: [Item] = []
    var trailing: [Item] = []
    var principal: [Item] = []

    /// What the title opens.
    var titleMenu: Item?

    /// The bottom toolbar's items: a status item, or the bar's own.
    var bottom: [Item] = []

    /// Whether some of the bottom toolbar's items came as a group.
    var isBottomGrouped = false

    var isEmpty: Bool { leading.isEmpty && trailing.isEmpty && principal.isEmpty }

    init(_ storage: ToolbarStorage?) {
        // A primary action is the last at the trailing edge, wherever it is said (FileManager, motu's run 52137570800).
        var primary: [Item] = []
        defer { trailing += primary }
        for entry in storage?.entries ?? [] {
            let items: [ToolbarStorage.Item] = switch entry.kind {
            case let .item(item): [item]
            case let .group(group): group.items
            default: []
            }
            for item in items where !item.isHidden {
                // Before iOS 26 there is no glass for a fixed space to part.
                guard _HeadlessLook.isGlass || !item.options.contains(.isFixedSpace) && !item.options.contains(.isSearchField) else { continue }
                switch item.placement {
                case .navigation, .cancellationAction, .navigationBarLeading, ._navigationBarLeading,
                     .defaultNavigationBarLeading, ._implicitNavigation:
                    leading.append(Item(view: item.view, options: item.options))
                case .confirmationAction:
                    trailing.append(Item(view: item.view, isEmphasized: true, options: item.options))
                case .primaryAction:
                    primary.append(Item(view: item.view, options: item.options))
                case .automatic, .destructiveAction,
                     .navigationBarTrailing, ._navigationBarTrailing:
                    trailing.append(Item(view: item.view, options: item.options))
                case .principal:
                    principal.append(Item(view: item.view, options: item.options))
                case .navigationBarTitle:
                    titleMenu = Item(view: item.view, options: item.options)
                case .status, .bottomBar:
                    if case .group = entry.kind { isBottomGrouped = true }
                    bottom.append(Item(view: item.view, options: item.options))
                default:
                    // WIP: among them the secondary actions, in a menu on an iPhone: menus do not open here
                    // (Menu.swift).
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

// MARK: - ToolbarTitleMenu

private struct TitleOfMenuKey: EnvironmentKey {
    static var defaultValue: Text? { nil }
}

extension EnvironmentValues {
    fileprivate var titleOfMenu: Text? {
        get { self[TitleOfMenuKey.self] }
        set { self[TitleOfMenuKey.self] = newValue }
    }
}

/// A page's title with a sign that it opens (WIP: the sign's size and place are not measured).
private struct TitleMenuLabel: View {
    @Environment(\.titleOfMenu) private var title

    var body: some View {
        HStack(spacing: 4) {
            (title ?? Text(verbatim: "")).font(.headline).lineLimit(1)
            Image(systemName: "chevron.down.circle.fill").font(.footnote.weight(.semibold)).symbolRenderingMode(.hierarchical).foregroundStyle(.secondary)
        }
        .foregroundStyle(.primary)
    }
}

/// The title menu of a toolbar: what the title opens, where the title is in the bar.
@available(OpenSwiftUI_v4_0, *)
public struct ToolbarTitleMenu<Content>: ToolbarContent where Content: View {
    private var content: Content

    nonisolated public init() where Content == EmptyView { content = EmptyView() }

    nonisolated public init(@ViewBuilder content: () -> Content) { self.content = content() }

    public var body: some ToolbarContent {
        ToolbarItem(placement: ToolbarItemPlacement(role: .navigationBarTitle)) {
            Menu { content } label: { TitleMenuLabel() }
        }
    }
}

@available(*, unavailable)
extension ToolbarTitleMenu: Sendable {}

@available(OpenSwiftUI_v4_0, *)
extension View {
    /// Configures the toolbar title menu.
    nonisolated public func toolbarTitleMenu<C>(@ViewBuilder content: () -> C) -> some View where C: View {
        let menu = ToolbarTitleMenu(content: content)
        return toolbar { menu }
    }
}

// MARK: - navigationTitle

@available(OpenSwiftUI_v1_0, *)
extension View {
    /// Configures the view's title for purposes of navigation.
    nonisolated public func navigationTitle(_ title: Text) -> some View {
        // The innermost title is the one shown (motu's Thirteenths, ios-apps run 53129579236; Shaadify).
        transformPreference(NavigationTitleKey.self) { value in
            NavigationTitleKey.reduce(value: &value) { NavigationTitleStorage(title: title) }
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

/// A level being covered or uncovered dims, as the oracle's navigation controller dims it: a black
/// layer at 10 % over it (`rgba(0, 0, 0, 0.10)`), its opacity from 0 to 1 as a push covers the level and
/// back as a pop uncovers it, on the slide's spring (NavigationMotionProbe, capture 50748798611). Only
/// while it moves: at rest the oracle's covered view, and its dimming, are out of the window.
struct NavigationDimming: AnimatableModifier {
    var cover: CGFloat

    var animatableData: CGFloat {
        get { cover }
        set { cover = newValue }
    }

    func body(content: Content) -> some View {
        content.overlay {
            if cover > 0.001, cover < 0.999 {
                Color.black.opacity(0.1 * cover)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .opacity(cover < 0.999 ? 1 : 0)
    }
}

