//
//  ScrollTargetBehavior.swift
//  OpenSwiftUI
//
//  Written from the public interface and documentation of SwiftUI (MIT).
//  Status: a behavior moves where a released scroll view comes to rest. `viewAligned` has the views of the layout marked
//  as its target begin where the content does (from its documentation; which of two views iOS stops at is unverified).
//

public import Foundation
public import OpenCoreGraphicsShims
@_spi(ForOpenSwiftUIOnly)
public import OpenSwiftUICore

/// A type that defines the scroll behavior of a scrollable view.
@available(OpenSwiftUI_v5_0, *)
public protocol ScrollTargetBehavior {
    /// Updates the proposed target that a scrollable view should scroll to.
    func updateTarget(_ target: inout ScrollTarget, context: TargetContext)

    /// The context in which a scroll target behavior updates its scroll target.
    typealias TargetContext = ScrollTargetBehaviorContext
}

/// The context in which a scroll target behavior updates its scroll target.
@available(OpenSwiftUI_v5_0, *)
@dynamicMemberLookup
public struct ScrollTargetBehaviorContext {
    /// The original target when the scroll gesture began.
    public let originalTarget: ScrollTarget

    /// The current velocity of the scrollable view's scroll gesture.
    public let velocity: CGVector

    /// The size of the content of the scrollable view.
    public let contentSize: CGSize

    /// The size of the container of the scrollable view.
    public let containerSize: CGSize

    /// The axes in which the scrollable view is scrollable.
    public let axes: Axis.Set

    let environment: EnvironmentValues

    /// Where the target layout's views are, and how far into the scroll view they begin.
    var targets: [CGRect] = []
    var margins = EdgeInsets()

    public subscript<T>(dynamicMember keyPath: KeyPath<EnvironmentValues, T>) -> T {
        environment[keyPath: keyPath]
    }
}

/// The scroll behavior that aligns scroll targets to container-based geometry: a page at a time.
@available(OpenSwiftUI_v5_0, *)
public struct PagingScrollTargetBehavior: ScrollTargetBehavior {
    public init() {}

    public func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        func page(_ proposed: CGFloat, from start: CGFloat, _ length: CGFloat) -> CGFloat {
            guard length > 0 else { return proposed }
            let first = (start / length).rounded()
            return min(max((proposed / length).rounded(), first - 1), first + 1) * length
        }
        let from = context.originalTarget.rect.origin
        if context.axes.contains(.horizontal) {
            target.rect.origin.x = page(target.rect.origin.x, from: from.x, context.containerSize.width)
        }
        if context.axes.contains(.vertical) {
            target.rect.origin.y = page(target.rect.origin.y, from: from.y, context.containerSize.height)
        }
    }
}

/// The scroll behavior that aligns scroll targets to view-based geometry.
@available(OpenSwiftUI_v5_0, *)
public struct ViewAlignedScrollTargetBehavior: ScrollTargetBehavior {
    /// A type that defines the amount of views that can be scrolled at a time.
    public struct LimitBehavior: Sendable {
        enum Role: Sendable { case automatic, always, alwaysByFew, alwaysByOne, never }

        let role: Role

        public static var automatic: LimitBehavior { .init(role: .automatic) }
        public static var always: LimitBehavior { .init(role: .always) }
        public static var alwaysByFew: LimitBehavior { .init(role: .alwaysByFew) }
        public static var alwaysByOne: LimitBehavior { .init(role: .alwaysByOne) }
        public static var never: LimitBehavior { .init(role: .never) }
    }

    let limitBehavior: LimitBehavior

    public init(limitBehavior: LimitBehavior = .automatic) { self.limitBehavior = limitBehavior }

    /// How many views a finger goes past at most: a few where the screen is narrow, unless it is told otherwise.
    private func limit(_ context: TargetContext) -> Int? {
        switch limitBehavior.role {
        case .never: nil
        case .alwaysByOne: 1
        case .always, .alwaysByFew: 1
        case .automatic: context.axes.contains(.horizontal) && context.environment.horizontalSizeClass != .regular ? 1 : nil
        }
    }

    public func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        guard !context.targets.isEmpty else { return }
        func aligned(_ proposed: CGFloat, from start: CGFloat, places: [CGFloat], upper: CGFloat, length: CGFloat) -> CGFloat {
            let rests = Set(places.map { min(max($0, 0), upper) }).sorted()
            func nearest(_ offset: CGFloat) -> Int { rests.indices.min { abs(rests[$0] - offset) < abs(rests[$1] - offset) }! }
            var index = nearest(proposed)
            if let limit = limit(context) {
                // Views narrower than the scroll view go by as many as it shows.
                let first = nearest(start), step = rests.count > 1 ? (rests.last! - rests[0]) / CGFloat(rests.count - 1) : length
                let most = limitBehavior.role == .alwaysByOne ? limit : max(limit, Int(length / max(step, 1)))
                index = min(max(index, first - most), first + most)
            }
            return rests[min(max(index, 0), rests.count - 1)]
        }
        let from = context.originalTarget.rect.origin
        if context.axes.contains(.horizontal) {
            target.rect.origin.x = aligned(
                target.rect.origin.x, from: from.x, places: context.targets.map { $0.minX - context.margins.leading },
                upper: max(0, context.contentSize.width - context.containerSize.width), length: context.containerSize.width
            )
        }
        if context.axes.contains(.vertical) {
            target.rect.origin.y = aligned(
                target.rect.origin.y, from: from.y, places: context.targets.map { $0.minY - context.margins.top },
                upper: max(0, context.contentSize.height - context.containerSize.height), length: context.containerSize.height
            )
        }
    }
}

/// A type-erased scroll target behavior.
@available(OpenSwiftUI_v5_0, *)
public struct AnyScrollTargetBehavior: ScrollTargetBehavior {
    public var base: any ScrollTargetBehavior

    public init(_ base: some ScrollTargetBehavior) { self.base = base }

    public func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        base.updateTarget(&target, context: context)
    }
}

@available(OpenSwiftUI_v5_0, *)
extension ScrollTargetBehavior where Self == PagingScrollTargetBehavior {
    /// The scroll behavior that aligns scroll targets to container-based geometry.
    public static var paging: PagingScrollTargetBehavior { .init() }
}

@available(OpenSwiftUI_v5_0, *)
extension ScrollTargetBehavior where Self == ViewAlignedScrollTargetBehavior {
    /// The scroll behavior that aligns scroll targets to view-based geometry.
    public static var viewAligned: ViewAlignedScrollTargetBehavior { .init() }

    public static func viewAligned(limitBehavior: ViewAlignedScrollTargetBehavior.LimitBehavior) -> Self {
        .init(limitBehavior: limitBehavior)
    }
}

@available(OpenSwiftUI_v5_0, *)
extension View {
    /// Sets the scroll behavior of views scrollable in the provided axes.
    nonisolated public func scrollTargetBehavior(_ behavior: some ScrollTargetBehavior) -> some View {
        transformEnvironment(\.scrollConfiguration) { $0.targetBehavior = behavior }
    }

    /// Configures the outermost layout as a scroll target layout.
    nonisolated public func scrollTargetLayout(isEnabled: Bool = true) -> some View {
        environment(\.isScrollTargetLayout, isEnabled)
    }

    /// Configures whether this view is a scroll target.
    nonisolated public func scrollTarget(isEnabled: Bool = true) -> some View {
        self
    }
}

// MARK: - Content margins

/// The placement of margins.
@available(OpenSwiftUI_v5_0, *)
public struct ContentMarginPlacement: Sendable {
    enum Role: Sendable { case automatic, scrollContent, scrollIndicators }

    let role: Role

    /// The automatic placement.
    public static var automatic: ContentMarginPlacement { .init(role: .automatic) }

    /// Inset the content of scrollable views.
    public static var scrollContent: ContentMarginPlacement { .init(role: .scrollContent) }

    /// Inset the scroll indicators (which are not drawn).
    public static var scrollIndicators: ContentMarginPlacement { .init(role: .scrollIndicators) }
}

@available(OpenSwiftUI_v5_0, *)
extension View {
    /// Configures the content margin for a provided placement.
    nonisolated public func contentMargins(
        _ edges: Edge.Set = .all,
        _ insets: EdgeInsets,
        for placement: ContentMarginPlacement = .automatic
    ) -> some View {
        transformEnvironment(\.scrollConfiguration) { configuration in
            guard placement.role != .scrollIndicators else { return }
            configuration.contentMarginEdges.formUnion(edges)
            if edges.contains(.top) { configuration.contentMargins.top = insets.top }
            if edges.contains(.leading) { configuration.contentMargins.leading = insets.leading }
            if edges.contains(.bottom) { configuration.contentMargins.bottom = insets.bottom }
            if edges.contains(.trailing) { configuration.contentMargins.trailing = insets.trailing }
        }
    }

    /// Configures the content margin for a provided placement: `nil` leaves the system's.
    nonisolated public func contentMargins(
        _ edges: Edge.Set = .all,
        _ length: CGFloat?,
        for placement: ContentMarginPlacement = .automatic
    ) -> some View {
        contentMargins(
            length == nil ? [] : edges,
            EdgeInsets(top: length ?? 0, leading: length ?? 0, bottom: length ?? 0, trailing: length ?? 0),
            for: placement
        )
    }

    /// Configures the content margin for a provided placement.
    nonisolated public func contentMargins(_ length: CGFloat, for placement: ContentMarginPlacement = .automatic) -> some View {
        contentMargins(.all, length, for: placement)
    }
}
