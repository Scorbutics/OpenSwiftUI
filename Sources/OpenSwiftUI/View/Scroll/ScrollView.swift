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

/// The content, moved by the finger. The offset is how far the content is scrolled from its initial
/// position (positive: towards its end), always inside its bounds; a fling travels on as UIScrollView's
/// normal deceleration (0.998 a millisecond) takes it, about half a second of its velocity.
private struct ScrollingContent<Content: View>: View {
    var axes: Axis.Set
    var content: Content

    @State private var offset: CGSize = .zero
    /// The offset when the drag began.
    @State private var start: CGSize?
    @State private var extent = ScrollExtent()

    var body: some View {
        ScrollViewLayout(axes: axes, extent: extent) {
            content.offset(x: -offset.width, y: -offset.height)
        }
        .modifier(ScrollViewPlatformGroup())
        .contentShape(Rectangle())
        .simultaneousGesture(
            DragGesture(minimumDistance: 10)
                .onChanged { value in
                    let from = start ?? clamped(offset)
                    start = from
                    offset = clamped(from - along(value.translation))
                }
                .onEnded { value in
                    let from = start ?? clamped(offset)
                    start = nil
                    let here = clamped(from - along(value.translation))
                    offset = here
                    let velocity = along(value.velocity)
                    let speed = max(abs(velocity.width), abs(velocity.height))
                    guard speed > 50 else { return }
                    // Σ v·r^t over milliseconds: v / 1000 · r / (1 − r), r = 0.998.
                    let travel = velocity * (0.998 / 0.002 / 1000)
                    let target = clamped(here - travel)
                    // Until the speed falls under half a point a second.
                    let duration = min(2.5, max(0.2, log(0.5 / speed) / (1000 * log(0.998))))
                    withAnimation(.timingCurve(0.1, 0.6, 0.3, 1, duration: duration)) { offset = target }
                }
        )
    }

    /// `size` along the scroll axes only.
    private func along(_ size: CGSize) -> CGSize {
        CGSize(width: axes.contains(.horizontal) ? size.width : 0, height: axes.contains(.vertical) ? size.height : 0)
    }

    /// `offset` inside the content's bounds.
    private func clamped(_ offset: CGSize) -> CGSize {
        CGSize(
            width: min(max(0, offset.width), max(0, extent.content.width - extent.viewport.width)),
            height: min(max(0, offset.height), max(0, extent.content.height - extent.viewport.height))
        )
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
