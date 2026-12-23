//
//  NavigationStack.swift
//  OpenSwiftUI
//
//  Status: WIP. The root of a stack at rest, laid out as iPhone's navigation controller lays it out
//  in its window (motu oracle): the bar under the window's status bar, with the title the root asks
//  for (large, or inline), and the root centred in what the bar and the window's safe area leave.
//  A link pushes its destination (each level under its own bar, a pushed one's led by a back
//  button); dismissing a pushed view pops it. A push slides in from the trailing edge (a
//  spring not yet measured against the oracle). A value (a link's, or one in the stack's path) pushes
//  the view a navigationDestination(for:) gives for it, and the path follows what is pushed and
//  popped. Collapsing titles are not implemented.

public import Foundation
@_spi(Headless) public import OpenSwiftUICore

// MARK: - NavigationPath

/// A type-erased list of data representing the content of a navigation stack.
@available(OpenSwiftUI_v4_0, *)
public struct NavigationPath: Equatable {
    var values: [AnyHashable] = []

    /// Creates a new, empty navigation path.
    public init() {}

    /// Creates a new navigation path from the contents of a sequence.
    public init<S>(_ elements: S) where S: Sequence, S.Element: Hashable {
        values = elements.map { AnyHashable($0) }
    }

    /// The number of elements in this path.
    public var count: Int { values.count }

    /// A Boolean that indicates whether this path is empty.
    public var isEmpty: Bool { values.isEmpty }

    /// Appends a new value to the end of this path.
    public mutating func append<V>(_ value: V) where V: Hashable {
        values.append(AnyHashable(value))
    }

    /// Removes values from the end of this path.
    public mutating func removeLast(_ k: Int = 1) {
        values.removeLast(k)
    }
}

/// The path a stack was given, whatever its type.
struct NavigationPathAccess {
    var values: @MainActor () -> [AnyHashable]
    var append: @MainActor (AnyHashable) -> Void
    /// Keeps the first `count` values.
    var keep: @MainActor (Int) -> Void
}

// MARK: - Destinations by value

/// What the `navigationDestination(for:)` modifiers of one level show for a value, by its type.
struct NavigationDestinationsKey: PreferenceKey {
    struct Entry: Equatable {
        /// New each time the modifier is evaluated: its closure cannot be compared.
        var version: Int
        var view: (AnyHashable) -> AnyView?

        static func == (a: Entry, b: Entry) -> Bool { a.version == b.version }
    }

    static var defaultValue: [ObjectIdentifier: Entry] { [:] }

    static func reduce(value: inout [ObjectIdentifier: Entry], nextValue: () -> [ObjectIdentifier: Entry]) {
        value.merge(nextValue()) { first, _ in first }
    }
}

/// What one type's values show, as its modifier last said it.
private final class NavigationDestination: ObservableObject {
    @Published var entry: NavigationDestinationsKey.Entry

    init(_ entry: NavigationDestinationsKey.Entry) { self.entry = entry }
}

/// A stack's destinations by value. Those of the level closest to the root win, as documented. A
/// pushed view follows only the levels under it: what it declares itself never updates it.
private final class NavigationDestinations: ObservableObject {
    private struct Key: Hashable {
        var depth: Int
        var type: ObjectIdentifier
    }

    /// Published when a type is declared for the first time: a path may be set before that.
    @Published private var known: [Key: NavigationDestination] = [:]

    func declare(_ entries: [ObjectIdentifier: NavigationDestinationsKey.Entry], at depth: Int) {
        for (type, entry) in entries {
            let key = Key(depth: depth, type: type)
            if let destination = known[key] {
                if destination.entry != entry { destination.entry = entry }
            } else {
                known[key] = NavigationDestination(entry)
            }
        }
    }

    func destination(for value: AnyHashable, under depth: Int) -> NavigationDestination? {
        let type = ObjectIdentifier(Swift.type(of: value.base))
        return (0 ..< depth).lazy.compactMap { self.known[Key(depth: $0, type: type)] }.first
    }
}

/// A pushed value's view, found once it is shown.
private struct NavigationValueView: View {
    var value: AnyHashable
    var depth: Int
    @ObservedObject var destinations: NavigationDestinations

    var body: some View {
        if let destination = destinations.destination(for: value, under: depth) {
            Shown(value: value, destination: destination)
        } else {
            // A value no destination takes: nothing to show, and it says so.
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
        }
    }

    private struct Shown: View {
        var value: AnyHashable
        @ObservedObject var destination: NavigationDestination

        var body: some View { destination.entry.view(value) }
    }
}

// MARK: - NavigationStack

@available(OpenSwiftUI_v4_0, *)
public struct NavigationStack<Data, Root>: View where Root: View {
    var root: Root

    /// The path it was given to follow, if any.
    var path: NavigationPathAccess?

    @State
    private var destinations = NavigationDestinations()

    /// What links pushed on the root, bottom first.
    @State
    private var pushed: [NavigationPushed] = []

    /// Each level's title, by depth: what the level above shows on its back button.
    @State
    private var titles: [Int: Text] = [:]

    /// How far the back swipe has moved the top level, as a fraction of the stack's width (0: none).
    @State
    private var swipe: CGFloat = 0

    /// The stack's width, which the back swipe is measured against.
    @State
    private var width: CGFloat = 0

    public init(@ViewBuilder root: () -> Root) where Data == NavigationPath {
        self.root = root()
    }

    /// Creates a navigation stack that manages its presented views with a binding to a navigation
    /// path.
    public init(path: Binding<NavigationPath>, @ViewBuilder root: () -> Root) where Data == NavigationPath {
        self.root = root()
        self.path = NavigationPathAccess(
            values: { path.wrappedValue.values },
            append: { path.wrappedValue.values.append($0) },
            keep: { path.wrappedValue.values.removeLast(path.wrappedValue.values.count - $0) }
        )
    }

    /// Creates a navigation stack with homogeneous navigation state that you can control.
    public init(path: Binding<Data>, @ViewBuilder root: () -> Root)
        where Data: MutableCollection, Data: RandomAccessCollection, Data: RangeReplaceableCollection, Data.Element: Hashable {
        self.root = root()
        self.path = NavigationPathAccess(
            values: { path.wrappedValue.map { AnyHashable($0) } },
            append: { value in if let element = value.base as? Data.Element { path.wrappedValue.append(element) } },
            keep: { count in path.wrappedValue.removeLast(path.wrappedValue.count - count) }
        )
    }

    /// Pushes and pops until the values pushed are the path's.
    @MainActor
    private func follow(_ values: [AnyHashable], animated: Bool) {
        let shown = pushed.filter { !$0.leaving && $0.value != nil }
        let same = zip(shown, values).prefix { $0.value == $1 }.count
        if same < shown.count { NavigationPushed.pop(shown[same].id, from: $pushed) }
        for (index, value) in values.enumerated().dropFirst(same) {
            // Several at once: only the last is seen to slide in.
            show(value, at: index, animated: animated && index == values.count - 1)
        }
    }

    @MainActor
    private func show(_ value: AnyHashable, at index: Int, animated: Bool) {
        let path = path
        NavigationPushed.push(
            AnyView(NavigationValueView(
                value: value, depth: pushed.filter { !$0.leaving }.count + 1, destinations: destinations
            )), value: value, on: $pushed, animated: animated
        ) {
            // Popped by its back button: the path is told. Popped because the path changed, it knows.
            if let path, path.values().count > index, path.values()[index] == value { path.keep(index) }
        }
    }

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
                back: nil
            )
            .onPreferenceChange(NavigationDestinationsKey.self) { [destinations] in destinations.declare($0, at: 0) }
            .transformPreference(NavigationDestinationsKey.self) { $0 = [:] }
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
                    back: NavigationBack(title: titles[depth - 1]) {
                        NavigationPushed.pop(entry.id, from: stack)
                    }
                )
                .onPreferenceChange(NavigationDestinationsKey.self) { [destinations] in destinations.declare($0, at: depth) }
                .transformPreference(NavigationDestinationsKey.self) { $0 = [:] }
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
            pushValue: { value in
                if let path { path.append(value) } else { show(value, at: 0, animated: true) }
            }
        ))
        .environment(\.isInListRow, false)
        .onChange(of: path?.values() ?? []) { _, values in
            if path != nil { follow(values, animated: true) }
        }
        .onAppear { if let path { follow(path.values(), animated: false) } }
        // A container: what it shows is read together, its content before its bar (the order of
        // the navigation controller's views).
        .accessibilityElement(children: .contain)
    }
}

extension NavigationStack {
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
    /// The value it is the destination of, when one pushed it.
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
    /// Pushes the view a `navigationDestination(for:)` gives for a value, through the stack's path.
    var pushValue: @MainActor (AnyHashable) -> Void

    init(
        push: @escaping @MainActor (AnyView, Bool, (@MainActor () -> Void)?) -> Int,
        pop: @escaping @MainActor (Int) -> Void,
        pushValue: @escaping @MainActor (AnyHashable) -> Void = { _ in }
    ) {
        self.push = push
        self.pop = pop
        self.pushValue = pushValue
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
    /// How far it is covered (1 under another level, 0 on top; between, while a back swipe uncovers it).
    var cover: CGFloat
    /// The stack's width, which a covered level moves 30 % of.
    var width: CGFloat
    /// Whether its bar is going rather than coming, as it moves (NavigationBarTransit).
    var isBarLeaving: Bool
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
        // Each level is edited on its own: its bar's edit button and its list share the mode.
        level.modifier(EditModeScopeModifier(isActive: true))
    }

    private var level: some View {
        GeometryReader { proxy in
            let root = content.transformEnvironment(\.self) { environment in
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
            NavigationScrolled { scrolled, barScroll in
                NavigationStackLayout(
                    root: root,
                    title: title,
                    items: NavigationBarItems(toolbar),
                    back: isBackHidden ? nil : back,
                    isBarHidden: barAppearance[.navigationBar]?.visibility == .hidden,
                    search: search.flatMap { $0.isInDrawer ? $0 : nil },
                    isBarLeaving: isBarLeaving,
                    frame: proxy.frame(in: .global),
                    safeArea: proxy.safeAreaInsets,
                    barScroll: barScroll,
                    scrolled: scrolled
                )
            }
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
        .modifier(NavigationLevelShift(fraction: -0.3 * cover, width: width))
        .modifier(NavigationDimming(cover: cover))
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

/// Keeps how far a level's content is scrolled, as its scroll view tells it, apart from the level: a
/// finger's every move changes this and what is under it alone.
private struct NavigationScrolled<Content: View>: View {
    @ViewBuilder
    var content: (CGFloat, BarScroll) -> Content

    @State
    private var scrolled: CGFloat = 0

    @State
    private var barScroll = BarScroll()

    var body: some View {
        let told = $scrolled
        barScroll.moved = { if told.wrappedValue != $0 { told.wrappedValue = $0 } }
        return content(scrolled, barScroll)
    }
}

/// The stack laid out in its window: where the bar is, and what it leaves the root.
///
/// Scrolled, the content takes the large title's height first, point for point, its title clipped where
/// the bar's 44 points end; then the title is inline, and the bar draws its background over what goes on
/// under it (the oracle, motu's ScrollEdgeProbe, capture 51113133664: a bar of 100⅓ points, blurred, its
/// title in the middle, a line under it).
private struct NavigationStackLayout<Root: View>: View, Animatable {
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
    /// Whether the bar is going rather than coming, as its level moves.
    var isBarLeaving: Bool
    /// The stack's frame in the window.
    var frame: CGRect
    /// The safe area the stack was given, for a window the renderer does not describe.
    var safeArea: EdgeInsets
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
        let hasBar = !isBarHidden && (titleText != nil || !items.isEmpty || search != nil || back != nil)
        let largeHeight = isLarge ? NavigationBar.largeTitleHeight : 0
        let collapse = hasBar ? min(max(scrolled, 0), largeHeight) : 0
        let barHeight = NavigationBar.barHeight + largeHeight - collapse
            + (search != nil ? NavigationBar.drawerHeight : 0)
        let hasBottomBar = !items.bottom.isEmpty
        let top = hasBar ? barTop + barHeight : max(0, window.safeArea.top - frame.minY)
        let safeBottom = max(0, frame.maxY - (window.size.height - window.safeArea.bottom))
        // A tab bar under the stack is safe area it was given.
        let bottom = max(safeBottom, safeArea.bottom) + (hasBottomBar ? BottomBar.height : 0)
        ZStack(alignment: .top) {
            root
                .environment(\.navigationBarScroll, hasBar ? barScroll : nil)
                .environment(\.navigationBarCollapse, collapse)
                .environment(\.isUnderLargeTitle, hasBar && isLarge)
                .environment(\.containerRelativeSize, CGSize(width: frame.width, height: frame.height - top - collapse - bottom))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // The bars are safe area: the content keeps clear of them, and what ignores the safe
                // area (a list's background, a colour behind the screen) goes on under them. As padding
                // does, they add to the size the content asks for.
                .safeAreaPadding(EdgeInsets(top: top, leading: 0, bottom: bottom, trailing: 0))
                .accessibilityElement(children: .contain)
            if hasBar {
                let arrival = NavigationBarTransit.arrival(shift: shift, width: frame.width, leaving: isBarLeaving)
                if scrolled > largeHeight {
                    BarBackground(edge: .bottom)
                        .frame(height: barTop + barHeight)
                        .opacity(arrival)
                        .modifier(NavigationLevelTranslation(dx: -shift))
                }
                NavigationBar(
                    title: titleText, isLarge: isLarge, items: items, back: back, search: search,
                    titleAway: shift > 0 ? 1 - arrival : 0, width: frame.width, collapse: collapse
                )
                // However wide its items are, the bar is its stack's width, and does not widen the page.
                .frame(width: frame.width)
                .opacity(arrival)
                .padding(.top, barTop)
                .accessibilityElement(children: .contain)
                .modifier(NavigationLevelTranslation(dx: -shift))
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
            // As much as the bar's title leaves room for: the level's title, else "Back", else the chevron
            // alone (UINavigationItem.backButtonTitle's documentation).
            ViewThatFits(in: .horizontal) {
                look(back.title ?? Text("Back"))
                look(Text("Back"))
                look(nil)
            }
        }
        .accessibilityLabel(back.title ?? Text("Back"))
        .padding(.leading, -8)
    }

    private func look(_ title: Text?) -> some View {
        HStack(spacing: 3) {
            Image(systemName: "chevron.backward").fontWeight(.semibold)
                .accessibilityHidden(true)  // the oracle reads a back button by its title
            if let title {
                title.lineLimit(1).fixedSize()
            }
        }
    }
}

/// Gives the back button what is left between the bar's leading edge and the title in its middle.
private struct NavigationBackRoom: Layout {
    /// How far the button is from the bar's edge, and at least from the title.
    var margin: CGFloat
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
        // `width` is the bar's between its margins.
        return max(0, (width + 2 * margin - title) / 2 - margin - Self.gap)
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
    /// How far an inline title still is from where it rests, as its level is pushed or popped
    /// (NavigationBarTransit); the bar's width.
    var titleAway: CGFloat = 0
    var width: CGFloat = 0
    /// How much of the large title's height the scrolled content has taken: all of it, the title is inline.
    var collapse: CGFloat = 0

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
        let largeHeight = isLarge ? Self.largeTitleHeight - collapse : 0
        ZStack(alignment: .topLeading) {
            Color.clear.frame(height: Self.barHeight + largeHeight)
            if let title, largeHeight > 0 {
                if collapse > 0 {
                    // Going up under the bar's 44 points, which cut it.
                    largeTitle(title)
                        .padding(.top, Self.largeTitleTop - collapse)
                        .frame(height: largeHeight, alignment: .top)
                        .clipped()
                        .padding(.top, Self.barHeight)
                } else {
                    largeTitle(title)
                        .padding(.top, Self.barHeight + Self.largeTitleTop)
                }
            } else if let title, items.principal.isEmpty {
                title
                    .font(.headline)
                    .lineLimit(1)
                    .modifier(NavigationInlineTitleArrival(away: titleAway, barWidth: width))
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
                        NavigationBackRoom(margin: Self.margin) {
                            NavigationBackButton(back: back)
                            // Measured, not seen: the title in the middle of the bar.
                            if largeHeight == 0, let title {
                                title.font(.headline).lineLimit(1).hidden()
                            }
                        }
                        .layoutPriority(1)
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
                    .padding(.top, Self.barHeight + largeHeight)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func largeTitle(_ title: Text) -> some View {
        title
            .font(.largeTitle.weight(.bold))
            .lineLimit(1)
            .padding(.leading, Self.margin)
            .accessibilityAddTraits(.isHeader)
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
        .headlessTextInput(field.edit)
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
    }
}

