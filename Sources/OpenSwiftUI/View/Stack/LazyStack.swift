//
//  LazyStack.swift
//  OpenSwiftUI
//
//  Written from the public interface and documentation of SwiftUI (MIT).
//  Status: WIP. A lazy stack makes its children as they come near what its scroll view shows (`LazyRows`), and
//  takes the whole length it is offered across its axis: the oracle's LazyVStack spans the width
//  its row offers it (its children placed by its alignment in it), as a lazy grid does. Pinned
//  section headers and footers are not pinned yet.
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
        LazyRows(axis: .vertical) {
            VStack(alignment: alignment, spacing: spacing) {
                content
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

    public var body: some View {
        LazyRows(axis: .horizontal) {
            HStack(alignment: alignment, spacing: spacing) {
                content
            }
        }
        // As tall as it is offered, as LazyVStack is as wide (the oracle, motu's recording of TrelloClone, run
        // 51589440962: a board of three lists fills its screen, the lists at its top).
        .frame(maxHeight: .infinity, alignment: Alignment(horizontal: .center, vertical: alignment))
    }
}

@available(*, unavailable)
extension LazyHStack: Sendable {}
