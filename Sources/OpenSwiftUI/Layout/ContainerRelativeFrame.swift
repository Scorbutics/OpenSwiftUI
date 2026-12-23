//
//  ContainerRelativeFrame.swift
//  OpenSwiftUI
//
//  Status: WIP. The containers known are the scroll view, the navigation stack and the window (the hosting
//  view); a split view's column is not one yet. A frame that changes with its container follows it one layout
//  later.

public import Foundation
public import OpenSwiftUICore

/// A frame as long as the container makes it, along the axes asked. Its content is offered that length and
/// aligned in it (the oracle, capture 50570961671, View.containerRelativeFrame's three cases in a 402-point
/// host: a text's frame 402 points wide; with a count of 2 and a spacing of 8, 197; with a length of 8, 8).
/// The first and the last still fail layout, for how a text narrower than a letter is measured here.
private struct ContainerRelativeFrameModifier: ViewModifier {
    var axes: Axis.Set
    var alignment: Alignment
    var length: (CGFloat, Axis) -> CGFloat

    @Environment(\.containerRelativeSize)
    private var container

    func body(content: Content) -> some View {
        content.frame(
            width: length(of: container.width, .horizontal),
            height: length(of: container.height, .vertical),
            alignment: alignment
        )
    }

    private func length(of container: CGFloat, _ axis: Axis) -> CGFloat? {
        guard axes.contains(axis == .horizontal ? .horizontal : .vertical), container.isFinite else { return nil }
        return max(0, length(container, axis))
    }
}

@available(OpenSwiftUI_v5_0, *)
extension View {
    /// Positions this view within an invisible frame with a size relative to the nearest container.
    nonisolated public func containerRelativeFrame(_ axes: Axis.Set, alignment: Alignment = .center) -> some View {
        modifier(ContainerRelativeFrameModifier(axes: axes, alignment: alignment) { length, _ in length })
    }

    /// Positions this view within an invisible frame that spans `span` of the `count` equal parts, `spacing`
    /// apart, the nearest container is divided into.
    nonisolated public func containerRelativeFrame(
        _ axes: Axis.Set, count: Int, span: Int = 1, spacing: CGFloat, alignment: Alignment = .center
    ) -> some View {
        modifier(ContainerRelativeFrameModifier(axes: axes, alignment: alignment) { length, _ in
            let part = (length - spacing * CGFloat(count - 1)) / CGFloat(count)
            return part * CGFloat(span) + spacing * CGFloat(span - 1)
        })
    }

    /// Positions this view within an invisible frame of the length the closure gives for the nearest
    /// container's.
    nonisolated public func containerRelativeFrame(
        _ axes: Axis.Set, alignment: Alignment = .center, _ length: @escaping (CGFloat, Axis) -> CGFloat
    ) -> some View {
        modifier(ContainerRelativeFrameModifier(axes: axes, alignment: alignment, length: length))
    }
}
