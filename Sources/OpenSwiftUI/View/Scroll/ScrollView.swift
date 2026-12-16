//
//  ScrollView.swift
//  OpenSwiftUI
//
//  Status: WIP. Lays out and clips like SwiftUI's scroll view at its initial position; scrolling,
//  indicators, content insets and scroll targets are not implemented.

public import Foundation
public import OpenSwiftUICore

/// A scrollable view.
///
/// The scroll view displays its content within the scrollable content region. Content is laid out
/// with no limit along the scroll axes, and the scroll view takes the space it is offered along them;
/// across them it is as large as its content.
///
/// This implementation shows the content at its initial position: it does not scroll yet.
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
        ScrollViewLayout(axes: axes) {
            content
        }
        .clipped()
    }
}

/// The content at the scroll view's initial offset: unlimited along the scroll axes, pinned to the
/// leading and top edges.
private struct ScrollViewLayout: Layout {
    var axes: Axis.Set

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
