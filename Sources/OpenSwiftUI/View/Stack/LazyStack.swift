//
//  LazyStack.swift
//  OpenSwiftUI
//
//  Written from the public interface and documentation of SwiftUI (MIT).
//  Status: WIP. A lazy stack makes its children as they come near what its scroll view shows (`LazyRows`), and
//  takes the whole length it is offered across its axis: the oracle's LazyVStack spans the width
//  its row offers it (its children placed by its alignment in it), as a lazy grid does.
//

public import OpenSwiftUICore

// MARK: - LazyVStack

/// A view that arranges its children in a line that grows vertically, creating items only as needed.
@available(OpenSwiftUI_v2_0, *)
public struct LazyVStack<Content>: View where Content: View {
    var alignment: HorizontalAlignment
    var spacing: CGFloat?
    var pinnedViews: PinnedScrollableViews
    var content: Content

    /// Creates a lazy vertical stack view with the given spacing, vertical alignment, pinning
    /// behavior, and content.
    public init(
        alignment: HorizontalAlignment = .center,
        spacing: CGFloat? = nil,
        pinnedViews: PinnedScrollableViews = .init(),
        @ViewBuilder content: () -> Content
    ) {
        self.alignment = alignment
        self.spacing = spacing
        self.pinnedViews = pinnedViews
        self.content = content()
    }

    public var body: some View {
        // With no spacing given, what its views prefer, as in a VStack (the oracle, motu's recording of EasyCrypto, run
        // 51589440962: padded cells 8 apart; two texts, none).
        Group {
            if pinnedViews.isEmpty {
                LazyRows(axis: .vertical) {
                    VStack(alignment: alignment, spacing: spacing) {
                        content
                    }
                }
            } else {
                let line = VStackLayout(alignment: alignment, spacing: spacing)
                PinnedSections(axis: .vertical, pinnedViews: pinnedViews, line: line, spacing: spacing, content: content) { rows in
                    LazyRows(axis: .vertical) { line { ForEach(rows) { $0 } } }
                }
            }
        }
        // The oracle's lazy stack is a point taller than its rows: they begin a third of a point
        // down (capture 50301027168, LazyVStack with and without spacing: 42⅓ points for two
        // 20⅔-point texts, 46⅓ with 4 between them).
        .padding(EdgeInsets(top: 1.0 / 3, leading: 0, bottom: 2.0 / 3, trailing: 0))
        .frame(maxWidth: .infinity, alignment: Alignment(horizontal: alignment, vertical: .center))
        // Its rows are read together, in order (a collection view's cells).
        .accessibilityElement(children: .contain)
    }
}

@available(*, unavailable)
extension LazyVStack: Sendable {}

// MARK: - LazyHStack

/// A view that arranges its children in a line that grows horizontally, creating items only as
/// needed.
@available(OpenSwiftUI_v2_0, *)
public struct LazyHStack<Content>: View where Content: View {
    var alignment: VerticalAlignment
    var spacing: CGFloat?
    var pinnedViews: PinnedScrollableViews
    var content: Content

    /// Creates a lazy horizontal stack view with the given spacing, vertical alignment, pinning
    /// behavior, and content.
    public init(
        alignment: VerticalAlignment = .center,
        spacing: CGFloat? = nil,
        pinnedViews: PinnedScrollableViews = .init(),
        @ViewBuilder content: () -> Content
    ) {
        self.alignment = alignment
        self.spacing = spacing
        self.pinnedViews = pinnedViews
        self.content = content()
    }

    @Environment(\.scrollHost) private var host

    public var body: some View {
        let line = LazyLineLayout(stack: HStackLayout(alignment: alignment, spacing: spacing), scroll: host?.along(.horizontal))
        Group {
            if pinnedViews.isEmpty {
                LazyRows(axis: .horizontal) { line { content } }
            } else {
                PinnedSections(axis: .horizontal, pinnedViews: pinnedViews, line: line, spacing: spacing, content: content) { rows in
                    LazyRows(axis: .horizontal) { line { ForEach(rows) { $0 } } }
                }
            }
        }
        // As tall as it is offered, as LazyVStack is as wide (the oracle, motu's recording of TrelloClone, run
        // 51589440962: a board of three lists fills its screen, the lists at its top).
        .frame(maxHeight: .infinity, alignment: Alignment(horizontal: .center, vertical: alignment))
    }
}

@available(*, unavailable)
extension LazyHStack: Sendable {}

/// A row that is offered no height has that of the views that show first: one further on takes no more, and is laid out
/// in it (the oracle, motu's recording of cronica, run 52423495380: a row of cards 368 tall, the third, past the
/// screen's edge, 388 by its two-line title; it is 352, on one line, and what is under the row is not pushed down).
private struct LazyLineLayout: Layout {
    var stack: HStackLayout
    var scroll: ScrollHost?

    typealias Cache = HStackLayout.Cache

    func makeCache(subviews: Subviews) -> Cache { stack.makeCache(subviews: subviews) }

    func updateCache(_ cache: inout Cache, subviews: Subviews) { stack.updateCache(&cache, subviews: subviews) }

    private func offer(_ proposal: ProposedViewSize, _ subviews: Subviews) -> ProposedViewSize {
        guard proposal.height == nil, let shown = scroll?.viewport.width, shown > 0 else { return proposal }
        var x: CGFloat = 0, height: CGFloat = 0
        for (index, subview) in subviews.enumerated() {
            guard x < shown else { return ProposedViewSize(width: proposal.width, height: height) }
            let size = subview.sizeThatFits(.unspecified)
            height = max(height, size.height)
            x += size.width
            if index + 1 < subviews.count {
                x += stack.spacing ?? subview.spacing.distance(to: subviews[index + 1].spacing, along: .horizontal)
            }
        }
        return proposal
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        stack.sizeThatFits(proposal: offer(proposal, subviews), subviews: subviews, cache: &cache)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        stack.placeSubviews(in: bounds, proposal: offer(proposal, subviews), subviews: subviews, cache: &cache)
    }

    func spacing(subviews: Subviews, cache: inout Cache) -> ViewSpacing { stack.spacing(subviews: subviews, cache: &cache) }

    func explicitAlignment(
        of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache
    ) -> CGFloat? {
        stack.explicitAlignment(of: guide, in: bounds, proposal: offer(proposal, subviews), subviews: subviews, cache: &cache)
    }

    func explicitAlignment(
        of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache
    ) -> CGFloat? {
        stack.explicitAlignment(of: guide, in: bounds, proposal: offer(proposal, subviews), subviews: subviews, cache: &cache)
    }
}
