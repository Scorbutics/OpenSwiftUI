//
//  HeadlessRendererHost.swift
//  OpenSwiftUICore
//
//  Status: OpenSwiftUI addition. A host with no window and no platform renderer: it renders a view
//  at a size and a scale, and hands back what it drew as data (`_HeadlessSnapshot`).

#if !OPENSWIFTUI_SWIFTUI_RENDERER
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
        host = HeadlessRendererHost(
            rootView: rootView,
            width: width,
            height: height,
            scale: scale,
            safeArea: safeArea,
            environment: environment,
            touches: touches
        )
    }

    /// Replaces the view, keeping its state where its identity is unchanged.
    public func update(rootView: AnyView) {
        host.rootView = rootView
        host.invalidateProperties(.rootView)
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

    /// Lays the view out, runs the animations it starts to their end, and returns what it draws.
    public func render() -> _HeadlessSnapshot {
        host.renderSnapshot()
    }

    /// Whether what the last ``render()`` set in motion has no end (`repeatForever`): it drew it where it was
    /// after ten seconds.
    public var isEndless: Bool { host.isEndless }

    /// LIVE: one frame, `interval` seconds after the last — the clock moves by that much and the view
    /// is rendered once, at the size it has, what is in motion drawn where it is then. Nothing settles.
    public func renderFrame(after interval: Double) -> _HeadlessSnapshot {
        host.renderLiveFrame(after: interval)
    }

    /// When the view wants its next frame, in seconds from its last: an animation's next tick, or a
    /// change of its state (0). Nil while nothing moves or changed.
    public var nextFrameIn: Double? {
        host.nextFrameIn
    }
}

// MARK: - HeadlessTouchTracker

/// When a sequence of touches is over: every finger lifted, and the gestures under them ended or failed. The
/// gestures then start anew, as UIKit resets a gesture recognizer; without it the next touch goes to the
/// gestures of the last one, and nowhere if what they were on is covered (a sheet it opened).
package final class HeadlessTouchTracker: EventBindingManagerDelegate {
    private var fingers: Set<Int> = []
    private var isOver = false

    package func follow(_ finger: Int, isDown: Bool) {
        if isDown { fingers.insert(finger) } else { fingers.remove(finger) }
    }

    package func didUpdate(phase: GesturePhase<Void>, in eventBindingManager: EventBindingManager) {
        isOver = phase.isTerminal
    }

    package func resetIfOver(_ manager: EventBindingManager) {
        guard isOver, fingers.isEmpty else { return }
        isOver = false
        manager.reset()
    }
}

// MARK: - HeadlessRendererHost

final package class HeadlessRendererHost: ViewRendererHost, ViewGraphRenderDelegate {
    package let viewGraph: ViewGraph
    package var rootView: AnyView
    package private(set) var environment: EnvironmentValues
    package let width: CGFloat
    package let height: CGFloat?
    package let scale: CGFloat
    package let safeArea: EdgeInsets
    package private(set) var size: CGSize = .zero
    package var roundsFittingHeightUp = false
    /// The soonest a render asked to be followed by another (an animation running), in seconds; nil
    /// when nothing is in motion.
    private var pendingUpdate: Double?

    package var currentTimestamp: Time = .zero
    /// Where a finger's events go (``_HeadlessRenderer/touch(_:id:at:)``): to the gestures under it, as a
    /// hosting view's gesture recognizer sends them.
    /// Touches reach a gesture only in a host made with `touches` (its graph computes its responders).
    package private(set) lazy var eventBindingManager: EventBindingManager = {
        let manager = EventBindingManager()
        manager.host = self
        manager.delegate = touchTracker
        return manager
    }()

    package let touchTracker = HeadlessTouchTracker()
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

    package func renderSnapshot() -> _HeadlessSnapshot {
        // The height that fits the width (asked with no height proposed, as a hosting view sizes
        // itself), then the frame laid out at that size. The first pass only brings the graph up to
        // date: at the given height, or none. Never an infinite one: a view that divides its space
        // (a GeometryReader keeping an aspect ratio) would lay out at NaN.
        size = CGSize(width: width, height: height ?? 0)
        invalidateProperties([.size, .containerSize])
        render(updateDisplayList: false, targetTimestamp: nil)
        let fitting = Update.ensure {
            viewGraph.sizeThatFits(_ProposedSize(width: width, height: height))
        }
        size = CGSize(width: width, height: height ?? fitted(fitting.height))
        invalidateProperties([.size, .containerSize])
        pendingUpdate = nil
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
        let list = Update.ensure { viewGraph.rootDisplayList?.0 } ?? DisplayList()
        // The display list it settled on, printed as the view renderer prints each one it draws
        // (OPENSWIFTUI_PRINT_TREE, SwiftUI's SWIFTUI_PRINT_TREE): to be set beside the oracle's.
        if ProcessEnvironment.bool(forKey: "OPENSWIFTUI_PRINT_TREE") ?? false {
            print("View \(address(of: self)) at \(currentTimestamp):\n\(list.description)")
        }
        return _HeadlessSnapshot(list, size: size, scale: scale)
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

    package var nextFrameIn: Double? { nextFrame() }

    /// Whether the last render was still in motion when its clock had run ``settleLimit``.
    package private(set) var isEndless = false

    package func renderLiveFrame(after interval: Double) -> _HeadlessSnapshot {
        // Drawn live from its first frame, it has its size from the start: what a view makes once (a UIKit
        // view, from a GeometryReader's size) would else be made for no size at all.
        guard size != .zero else { return renderSnapshot() }
        pendingUpdate = nil
        render(interval: max(interval, 0), targetTimestamp: nil)
        let list = Update.ensure { viewGraph.rootDisplayList?.0 } ?? DisplayList()
        return _HeadlessSnapshot(list, size: size, scale: scale)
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
#endif
