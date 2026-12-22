//
//  ScrollView.swift
//  OpenSwiftUI
//
//  Status: WIP. Lays out and clips like SwiftUI's scroll view, at rest at its initial position. Off
//  UIKit a finger drags its content along its axes and a fling decelerates as UIScrollView's normal
//  rate does, inside the content's bounds; indicators, bouncing, content insets, scroll targets and
//  scrollTo are not implemented.

public import Foundation
@_spi(ForOpenSwiftUIOnly)
public import OpenSwiftUICore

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
        ScrollingContent(axes: axes, content: content)
        #endif
    }
}

#if !(canImport(CoreText) && canImport(Darwin))
/// The content and the viewport a scroll view last laid out: how far it can scroll.
private final class ScrollExtent {
    var content: CGSize = .zero
    var viewport: CGSize = .zero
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
    /// Where a fling or a bounce shows the content now, along each axis, while one runs.
    @State private var shownX = ScrollMotion.Shown()
    @State private var shownY = ScrollMotion.Shown()
    /// The offset when the drag began.
    @State private var start: CGSize?
    @State private var extent = ScrollExtent()

    var body: some View {
        ScrollViewLayout(axes: axes, extent: extent) {
            content.offset(x: -offsetX, y: -offsetY)
        }
        .modifier(ScrollViewPlatformGroup())
        .highPriorityGesture(
            // From the finger's first 5 points, as the oracle's scroll view: its content moves on the
            // first 5-point step of a finger and follows the whole translation (motu's ScrollMotionProbe,
            // captures 50755749498 and 50921653622: finger 5, content 2.67 past the edge, banded).
            DragGesture(minimumDistance: 5)
                .onChanged { value in
                    if start == nil {
                        // A finger stops a fling or a bounce where it shows the content.
                        var stop = Transaction(animation: nil)
                        stop.disablesAnimations = true
                        withTransaction(stop) {
                            if let x = shownX.take() { offsetX = x }
                            if let y = shownY.take() { offsetY = y }
                        }
                    }
                    let from = start ?? CGSize(width: offsetX, height: offsetY)
                    start = from
                    if axes.contains(.horizontal) {
                        offsetX = ScrollMotion.banded(from.width - value.translation.width, in: bounds(.horizontal))
                    }
                    if axes.contains(.vertical) {
                        offsetY = ScrollMotion.banded(from.height - value.translation.height, in: bounds(.vertical))
                    }
                }
                .onEnded { value in
                    let from = start ?? CGSize(width: offsetX, height: offsetY)
                    start = nil
                    if axes.contains(.horizontal) {
                        let raw = from.width - value.translation.width
                        release($offsetX, raw: raw, velocity: -value.velocity.width, bounds: bounds(.horizontal), shown: shownX)
                    }
                    if axes.contains(.vertical) {
                        let raw = from.height - value.translation.height
                        release($offsetY, raw: raw, velocity: -value.velocity.height, bounds: bounds(.vertical), shown: shownY)
                    }
                }
        )
    }

    /// The offsets the content can rest at along `axis`, and the viewport's length along it.
    private func bounds(_ axis: Axis) -> ScrollMotion.Bounds {
        let content = axis == .horizontal ? extent.content.width : extent.content.height
        let viewport = axis == .horizontal ? extent.viewport.width : extent.viewport.height
        return ScrollMotion.Bounds(upper: max(0, content - viewport), viewport: viewport)
    }

    /// The finger lifted: the offset where the finger left it, then on as UIScrollView moves it.
    /// `velocity` is the content's (the finger's, reversed), in points a second.
    private func release(
        _ offset: Binding<CGFloat>,
        raw: CGFloat,
        velocity: CGFloat,
        bounds: ScrollMotion.Bounds,
        shown: ScrollMotion.Shown
    ) {
        let here = ScrollMotion.banded(raw, in: bounds)
        offset.wrappedValue = here
        guard let motion = ScrollMotion(from: here, velocity: velocity, bounds: bounds, shown: shown) else { return }
        withAnimation(Animation(motion)) { offset.wrappedValue = motion.rest }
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
/// Off UIKit there is no view to make: the group draws its list clipped to its size.
private struct ScrollViewPlatformGroup: RendererEffect, PlatformGroupFactory {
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
        ctx.clip(to: Path(CGRect(origin: .zero, size: size)))
        renderer.render(list: list, in: &ctx)
    }
}
#endif

/// The content at the scroll view's initial offset: unlimited along the scroll axes, pinned to the
/// leading and top edges.
private struct ScrollViewLayout: Layout {
    var axes: Axis.Set
    /// Where the layout says how far the content can scroll.
    #if !(canImport(CoreText) && canImport(Darwin))
    var extent: ScrollExtent?
    #endif

    private func contentProposal(_ proposal: ProposedViewSize) -> ProposedViewSize {
        ProposedViewSize(
            width: axes.contains(.horizontal) ? nil : proposal.width,
            height: axes.contains(.vertical) ? nil : proposal.height
        )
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
        #endif
        for subview in subviews {
            subview.place(
                at: bounds.origin,
                anchor: .topLeading,
                proposal: contentProposal(ProposedViewSize(bounds.size))
            )
        }
    }
}

@available(*, unavailable)
extension ScrollView: Sendable {}
