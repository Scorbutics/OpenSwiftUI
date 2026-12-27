//
//  HeadlessRendererHost.swift
//  OpenSwiftUICore
//
//  Status: OpenSwiftUI addition. A host with no window and no platform renderer: it renders a view
//  at a size and a scale, and hands back what it drew as data (`_HeadlessSnapshot`).

#if !OPENSWIFTUI_SWIFTUI_RENDERER
import OpenAttributeGraphShims
public import Foundation

// MARK: - _HeadlessRenderer

/// Renders one view without a window, for tools that read what a view draws: its display list as
/// data, at a size and a display scale.
///
///     let renderer = _HeadlessRenderer(rootView: AnyView(Text("Hello")), width: 402, scale: 3)
///     let snapshot = renderer.render()
///
/// The width is fixed and the height is the view's fitting height, unless one is given. `safeArea` is
/// what a device keeps clear around the view (a status bar, a home indicator): zero by default.
///
/// `touches`: the view takes a finger (``touch(_:id:at:time:)``), its gestures as on a device.
///
/// A render is SETTLED: animations and transitions it starts run to their end, on the renderer's own
/// clock, before it returns (see ``HeadlessRendererHost/settleAnimations()``).
@_spi(Headless)
public final class _HeadlessRenderer {
    package let host: HeadlessRendererHost

    public init(
        rootView: AnyView,
        width: CGFloat,
        height: CGFloat? = nil,
        scale: CGFloat = 1,
        safeArea: EdgeInsets = EdgeInsets(),
        environment: EnvironmentValues = EnvironmentValues(),
        touches: Bool = false
    ) {
        // One may be made and rendered while another updates: a view's body that has a picture drawn (motu's run of
        // GoCycling, whose rows draw their medals so).
        host = Graph.withoutUpdate {
            HeadlessRendererHost(
                rootView: rootView,
                width: width,
                height: height,
                scale: scale,
                safeArea: safeArea,
                environment: environment,
                touches: touches
            )
        }
    }

    /// Replaces the view, keeping its state where its identity is unchanged.
    public func update(rootView: AnyView) {
        host.rootView = rootView
        host.invalidateProperties(.rootView)
    }

    /// Gives the view another size, keeping its state, as a window that is resized or a device that
    /// turns: the next frame, settled or live, is laid out at it.
    ///
    ///     renderer.resize(width: 874, height: 402)
    ///     let turned = renderer.renderFrame(after: 0)
    ///
    /// A renderer made with a height takes the one given here; one that fits its view's height still
    /// does (at the next ``render()``), and ignores it.
    public func resize(width: CGFloat, height: CGFloat? = nil, safeArea: EdgeInsets = EdgeInsets()) {
        host.resize(width: width, height: height, safeArea: safeArea)
    }

    /// The size the view is laid out at, and draws in.
    public var size: CGSize {
        host.size
    }

    /// With no height given, the height the view fits is rounded up to a whole point before the view
    /// is laid out at it, as a hosting view its owner sizes to `ceil(sizeThatFits)` lays it out.
    public var roundsFittingHeightUp: Bool {
        get { host.roundsFittingHeightUp }
        set { host.roundsFittingHeightUp = newValue }
    }

    /// Whether a snapshot leaves out what cannot show: drawings wholly outside the view's bounds, or
    /// outside the bounds of the scroll view they are in (a long list's rows off screen). A shadow's
    /// caster is kept as far out as its blur reaches. Off by default: the oracle compares every item.
    /// On, a frame for a screen costs what the screen shows, not what its scroll views hold.
    public var cullsToBounds: Bool {
        get { host.cullsToBounds }
        set { host.cullsToBounds = newValue }
    }

    /// Lays the view out, runs the animations it starts to their end, and returns what it draws.
    public func render() -> _HeadlessSnapshot {
        Graph.withoutUpdate { host.renderSnapshot() }
    }

    /// Whether what the last ``render()`` set in motion has no end (`repeatForever`): it drew it where it was
    /// after ten seconds.
    public var isEndless: Bool { host.isEndless }

    /// LIVE: one frame, `interval` seconds after the last — the clock moves by that much and the view
    /// is rendered once, at the size it has, what is in motion drawn where it is then. Nothing settles.
    public func renderFrame(after interval: Double) -> _HeadlessSnapshot {
        host.renderLiveFrame(after: interval)
    }

    /// Whether each frame's phases are timed (``frameTimings``): off unless the environment variable
    /// `OPENSWIFTUI_HEADLESS_FRAME_TRACE` is set. Off, a frame costs one branch per phase more.
    public var tracesFrames: Bool {
        get { host.frameTracer != nil }
        set {
            guard newValue != tracesFrames else { return }
            host.frameTracer = newValue ? HeadlessFrameTracer() : nil
        }
    }

    /// The frames timed since the last call, oldest first, and the record starts afresh. Empty while
    /// ``tracesFrames`` is off.
    ///
    ///     renderer.tracesFrames = true
    ///     _ = renderer.renderFrame(after: 1.0 / 30)
    ///     for frame in renderer.takeFrameTimings() { print(frame.total) }
    public func takeFrameTimings() -> [_HeadlessFrameTiming] {
        host.frameTracer?.takeTimings() ?? []
    }

    /// LIVE, at a time: one frame with the renderer's clock at `timestamp` seconds, what is in motion
    /// drawn where it is then. Nothing settles, so an animation, a scroll or a push is stepped frame
    /// by frame: frames at the same timestamps draw the same, however many came before.
    ///
    ///     renderer.update(rootView: AnyView(Card(expanded: true)))
    ///     let start = renderer.currentTime
    ///     for frame in 0..<30 {
    ///         let snapshot = renderer.renderFrame(at: start + Double(frame) / 30)
    ///     }
    ///
    /// A view not rendered yet is first sized to fit, as ``render()`` sizes it, and keeps that size
    /// from then on. The clock never goes back: a `timestamp` before it renders at the clock as it is.
    public func renderFrame(at timestamp: Double) -> _HeadlessSnapshot {
        host.renderLiveFrame(at: timestamp)
    }

    /// When the view wants its next frame, in seconds from its last: an animation's next tick, or a
    /// change of its state (0). Nil while nothing moves or changed.
    ///
    /// After ``renderFrame(at:)``, an animation whose value has come to rest at its target (within
    /// 1e-4 of the change, two frames in a row) wants no frame, though it runs to its end: an
    /// interpolating spring keeps running long after it stops moving. A host stepping frames stops
    /// there; the next change asks again.
    public var nextFrameIn: Double? {
        host.nextFrameIn
    }
}

// MARK: - HeadlessRendererHost

final package class HeadlessRendererHost: ViewRendererHost, ViewGraphRenderDelegate {
    package let viewGraph: ViewGraph
    package var rootView: AnyView
    package private(set) var environment: EnvironmentValues
    package private(set) var width: CGFloat
    package private(set) var height: CGFloat?
    package let scale: CGFloat
    package private(set) var safeArea: EdgeInsets
    package private(set) var size: CGSize = .zero
    package var roundsFittingHeightUp = false
    package var cullsToBounds = false
    /// Whether the view was ever sized to fit (``renderSnapshot()``, ``renderLiveFrame(at:)``).
    private var hasRendered = false
    /// The soonest a render asked to be followed by another (an animation running), in seconds; nil
    /// when nothing is in motion.
    private var pendingUpdate: Double?

    package var currentTimestamp: Time = .zero
    /// Times each frame's phases (``_HeadlessFrameTiming``); nil, the default, unless
    /// `OPENSWIFTUI_HEADLESS_FRAME_TRACE` is set.
    package var frameTracer: HeadlessFrameTracer? =
        HeadlessFrameTracer.isEnabledByEnvironment ? HeadlessFrameTracer() : nil
    /// Where a finger's events go (``_HeadlessRenderer/touch(_:id:at:)``): to the gestures under it, as a
    /// hosting view's gesture recognizer sends them.
    /// Touches reach a gesture only in a host made with `touches` (its graph computes its responders).
    package private(set) lazy var eventBindingManager: EventBindingManager = {
        let manager = EventBindingManager()
        manager.host = self
        manager.delegate = self
        return manager
    }()
    /// The fingers down, and whether the gestures have ended or failed since the first of them.
    private var fingers: Set<Int> = []
    private var gesturesAreOver = false
    package var propertiesNeedingUpdate: ViewRendererHostProperties = .all
    package var renderingPhase: ViewRenderingPhase = .none
    package var externalUpdateCount: Int = .zero

    package init(
        rootView: AnyView,
        width: CGFloat,
        height: CGFloat?,
        scale: CGFloat,
        safeArea: EdgeInsets = EdgeInsets(),
        environment: EnvironmentValues,
        touches: Bool = false
    ) {
        self.rootView = rootView
        self.safeArea = safeArea
        self.width = width
        self.height = height
        self.scale = scale
        var environment = environment
        environment.displayScale = scale
        // The outermost container: the view's own size, less its safe area (its height only when given one).
        environment.containerRelativeSize = CGSize(
            width: width - safeArea.leading - safeArea.trailing,
            height: height.map { $0 - safeArea.top - safeArea.bottom } ?? .infinity
        )
        self.environment = environment
        Update.begin()
        viewGraph = ViewGraph(
            rootViewType: ModifiedContent<AnyView, HitTestBindingModifier>.self,
            // The responders only where a finger will touch the view: a render that is only looked at
            // computes no more than it did.
            requestedOutputs: touches ? [.displayList, .layout, .viewResponders] : [.displayList, .layout]
        )
        initializeViewGraph()
        Update.end()
    }

    /// Builds the accessibility tree from the next update on, as a screen reader being on would.
    package func enableAccessibility() {
        environment.accessibilityEnabled = true
        invalidateProperties(.environment)
    }

    package func resize(width: CGFloat, height: CGFloat?, safeArea: EdgeInsets) {
        self.width = width
        // Whether there is a height decides the root view's type (`updateRootView()`), so the state
        // under it: that never changes.
        if self.height != nil, let height { self.height = height }
        self.safeArea = safeArea
        size = CGSize(width: width, height: self.height ?? size.height)
        invalidateProperties([.rootView, .size, .containerSize, .safeArea])
    }

    package func renderSnapshot() -> _HeadlessSnapshot {
        HeadlessFrameTracer.with(frameTracer) { renderSettledSnapshot() }
    }

    private func renderSettledSnapshot() -> _HeadlessSnapshot {
        steppedFrames = false
        sizeToFit()
        render(targetTimestamp: nil)
        if settleAnimations(), height == nil {
            // At rest the view may fit another height (a row that animated in).
            let settled = Update.ensure {
                viewGraph.sizeThatFits(_ProposedSize(width: width, height: nil))
            }
            if fitted(settled.height) != size.height {
                size = CGSize(width: width, height: fitted(settled.height))
                invalidateProperties([.size, .containerSize])
                render(targetTimestamp: nil)
                settleAnimations()
            }
        }
        // The display list it settled on, printed as the view renderer prints each one it draws
        // (OPENSWIFTUI_PRINT_TREE, SwiftUI's SWIFTUI_PRINT_TREE): to be set beside the oracle's.
        return handOff(printsTree: ProcessEnvironment.bool(forKey: "OPENSWIFTUI_PRINT_TREE") ?? false)
    }

    /// The last snapshot's paths, as they were written.
    private let paths = HeadlessPathCache()

    /// The display list the graph holds now, as a snapshot: the hand-off of the last frame.
    private func handOff(printsTree: Bool = false) -> _HeadlessSnapshot {
        func snapshot() -> _HeadlessSnapshot {
            let list = Update.ensure { viewGraph.rootDisplayList?.0 } ?? DisplayList()
            if printsTree {
                print("View \(address(of: self)) at \(currentTimestamp):\n\(list.description)")
            }
            return _HeadlessSnapshot(list, size: size, scale: scale, culled: cullsToBounds, paths: paths)
        }
        guard let frameTracer else { return snapshot() }
        return frameTracer.handOff(snapshot)
    }

    /// The height that fits the width (asked with no height proposed, as a hosting view sizes
    /// itself), set as the size the next render lays the view out at. The pass that asks only brings
    /// the graph up to date: at the given height, or none. Never an infinite one: a view that divides
    /// its space (a GeometryReader keeping an aspect ratio) would lay out at NaN.
    private func sizeToFit() {
        size = CGSize(width: width, height: height ?? 0)
        invalidateProperties([.size, .containerSize])
        render(updateDisplayList: false, targetTimestamp: nil)
        let fitting = Update.ensure {
            viewGraph.sizeThatFits(_ProposedSize(width: width, height: height))
        }
        size = CGSize(width: width, height: height ?? fitted(fitting.height))
        invalidateProperties([.size, .containerSize])
        pendingUpdate = nil
        hasRendered = true
    }

    private func fitted(_ height: CGFloat) -> CGFloat {
        roundsFittingHeightUp ? height.rounded(.up) : height
    }

    // MARK: ViewRendererHost

    package func updateRootView() {
        // A window (a height given) is what a sheet or an alert is presented over; a view sized to
        // fit has none, and draws what it presents no more than the oracle's snapshot of a view does.
        let root = height == nil ? rootView : AnyView(HeadlessPresentationRoot(
            content: rootView,
            window: CGSize(width: width, height: height ?? 0),
            topInset: safeArea.top,
            bottomInset: safeArea.bottom
        ))
        viewGraph.setRootView(root.modifier(HitTestBindingModifier()))
    }

    package func updateEnvironment() {
        viewGraph.setEnvironment(environment)
    }

    package func updateTransform() {
        viewGraph.invalidateTransform()
    }

    package func updateSize() {
        viewGraph.setProposedSize(size)
    }

    package func updateSafeArea() {
        viewGraph.setSafeAreaInsets(safeArea)
    }

    package func updateContainerSize() {
        viewGraph.setContainerSize(.fixed(size))
    }

    package func updateFocusStore() {}

    package func updateFocusedItem() {}

    package func updateFocusedValues() {}

    package func updateAccessibilityEnvironment() {}

    package func `as`<T>(_ type: T.Type) -> T? {
        if ViewGraphRenderDelegate.self == T.self {
            return unsafeBitCast(self as any ViewGraphRenderDelegate, to: T.self)
        } else if EventGraphHost.self == T.self {
            return unsafeBitCast(self as any EventGraphHost, to: T.self)
        }
        return nil
    }

    /// What a display link would act on: the graph wants another frame after `delay` seconds.
    package func requestUpdate(after delay: Double) {
        pendingUpdate = min(pendingUpdate ?? delay, delay)
    }

    #if !os(WASI)
    /// A change made between two frames waits for the next one, as it does where a display link draws after
    /// each turn of the run loop. Applied in the run loop's own turns, several of them count as one frame's
    /// updates, and the last is dropped as a cycle (``UpdateCycleDetector``): a field edited as soon as it is
    /// there had no keyboard.
    package func beginTransaction() {
        guard !isRendering else { return }
        requestUpdate(after: 0)
    }
    #endif

    /// The longest the renderer's clock runs to settle one render: an animation that never ends
    /// (`repeatForever`) is drawn where it is then.
    package static let settleLimit: Double = 10
    /// The least the clock moves per frame while settling. Animations read the time, not the number
    /// of frames, so large steps reach the same end in fewer passes.
    package static let settleStep: Double = 0.5

    /// When the graph wants its next frame, in seconds from now: what it asked for in a render (an
    /// animation's next tick, `viewGraph.nextUpdate`) or through ``requestUpdate(after:)``. This host
    /// is no `DisplayList.ViewRenderer`, so `render` does not pass the graph's own time on to it.
    private func nextFrame() -> Double? {
        let next = viewGraph.nextUpdate.views.time
        let graph = next.seconds.isFinite ? max(next.seconds - currentTimestamp.seconds, 0) : nil
        switch (graph, pendingUpdate) {
        case let (a?, b?): return min(a, b)
        case let (a, b): return a ?? b
        }
    }

    package var nextFrameIn: Double? {
        let next = steppedFrames ? nextSteppedFrame() : nextFrame()
        #if os(WASI)
        // What waits for the main queue (a state change from a gesture, a timer) runs after a frame.
        if let due = WASIMainQueue.nextDue { return next.map { min($0, due) } ?? due }
        #endif
        return next
    }

    /// Whether the last render was a frame at a timestamp (``renderLiveFrame(at:)``).
    private var steppedFrames = false

    /// ``nextFrame()`` for a host that steps frames itself: an animation whose value has come to
    /// rest at its target asks for frames until it ends, a spring long after it stops moving, but
    /// draws nothing new in them. Only what still moves, or a change not drawn yet, wants a frame.
    private func nextSteppedFrame() -> Double? {
        // A change made since the frame (a gesture's state change) waits for the next one.
        if viewGraph.hasPendingTransactions || !propertiesNeedingUpdate.isEmpty {
            return 0
        }
        let nextUpdate = viewGraph.nextUpdate.views
        let graph = nextUpdate.time.seconds.isFinite && nextUpdate.isMoving
            ? max(nextUpdate.time.seconds - currentTimestamp.seconds, 0)
            : nil
        switch (graph, pendingUpdate) {
        case let (a?, b?): return min(a, b)
        case let (a, b): return a ?? b
        }
    }

    /// Whether the last render was still in motion when its clock had run ``settleLimit``.
    package private(set) var isEndless = false

    package func renderLiveFrame(after interval: Double) -> _HeadlessSnapshot {
        HeadlessFrameTracer.with(frameTracer) {
            // Drawn live from its first frame, it has its size from the start: what a view makes once (a UIKit
            // view, from a GeometryReader's size) would else be made for no size at all.
            guard size != .zero else { return renderSettledSnapshot() }
            steppedFrames = false
            pendingUpdate = nil
            render(interval: max(interval, 0), targetTimestamp: nil)
            return handOff()
        }
    }

    /// One frame with the clock at `timestamp` seconds, nothing settled. A view never rendered is
    /// first sized to fit, as ``renderSnapshot()`` sizes it, at that time; after that its size is
    /// kept, as a window keeps it while what is in it moves. The clock never goes back: a timestamp
    /// before it renders at the clock as it is.
    package func renderLiveFrame(at timestamp: Double) -> _HeadlessSnapshot {
        HeadlessFrameTracer.with(frameTracer) {
            if timestamp > currentTimestamp.seconds {
                // Set, not added to: a frame at a timestamp reads exactly that time.
                currentTimestamp = Time(seconds: timestamp)
            }
            if !hasRendered {
                sizeToFit()
            }
            pendingUpdate = nil
            render(targetTimestamp: nil)
            // What the frame asked for itself is in the graph's next update; the host's own changes
            // it applied asked for an update too (`graphDidChange`), which is done. Left: changes
            // still waiting for a frame.
            pendingUpdate = viewGraph.hasPendingTransactions || !propertiesNeedingUpdate.isEmpty ? 0 : nil
            steppedFrames = true
            return handOff()
        }
    }

    /// Runs what the last render set in motion to its end: while the graph asks for another frame,
    /// the clock moves on and the view is rendered again, as a display link would, without waiting.
    /// Returns whether anything was in motion.
    @discardableResult
    package func settleAnimations() -> Bool {
        var elapsed: Double = 0
        var moved = false
        while let delay = nextFrame(), elapsed < Self.settleLimit {
            pendingUpdate = nil
            let step = max(delay, Self.settleStep)
            elapsed += step
            moved = true
            render(interval: step, targetTimestamp: nil)
        }
        isEndless = nextFrame() != nil
        pendingUpdate = nil
        return moved
    }

    // MARK: ViewGraphRenderDelegate

    package var renderingRootView: AnyObject {
        self
    }

    package func updateRenderContext(_ context: inout ViewGraphRenderContext) {
        context.contentsScale = scale
        context.opaqueBackground = false
    }

    package func withMainThreadRender(wasAsync: Bool, _ body: () -> Time) -> Time {
        body()
    }
}

// MARK: - HeadlessRendererHost + EventGraphHost

/// A host with no window still has gestures: its view's responders (``HitTestBindingModifier``) take the
/// events ``eventBindingManager`` sends, and ``ViewRendererHost`` routes them into the graph.
extension HeadlessRendererHost: EventGraphHost {
    package var focusedResponder: ResponderNode? { nil }
}

extension HeadlessRendererHost: EventBindingManagerDelegate {
    package func didUpdate(phase: GesturePhase<Void>, in eventBindingManager: EventBindingManager) {
        switch phase {
        case .ended, .failed: gesturesAreOver = true
        default: gesturesAreOver = false
        }
    }

    /// One finger's touch. A first finger after gestures that ended or failed starts them afresh, as UIKit
    /// resets the recognizer that holds them: otherwise the touch after one whose gesture took its own view
    /// away (a link that pushes, a button that is replaced) is lost. Those still possible (the second
    /// tap of a double one) go on.
    package func send<Touch: EventType>(_ event: Touch, finger id: Int) -> Bool {
        if fingers.isEmpty, gesturesAreOver, case .began = event.phase {
            Update.ensure { eventBindingManager.reset() }
            gesturesAreOver = false
        }
        if event.phase.isTerminal { fingers.remove(id) } else { fingers.insert(id) }
        return !eventBindingManager.send([EventID(type: Touch.self, serial: id): event]).isEmpty
    }
}
#endif
