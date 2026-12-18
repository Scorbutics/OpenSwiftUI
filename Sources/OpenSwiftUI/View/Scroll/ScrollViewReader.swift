//
//  ScrollViewReader.swift
//  OpenSwiftUI
//
//  Written from the public interface and documentation of SwiftUI (MIT).
//  Status: WIP. The reader lays out its content as it is; the proxy's scrollTo(_:anchor:) does not
//  scroll yet (the headless renderer draws the scroll views it contains at rest).
//

public import OpenSwiftUICore

// MARK: - ScrollViewReader

/// A view that provides programmatic scrolling, by working with a proxy to scroll to known child
/// views.
@available(OpenSwiftUI_v2_0, *)
@frozen
public struct ScrollViewReader<Content>: View where Content: View {
    /// The view builder that creates the reader's content.
    public var content: (ScrollViewProxy) -> Content

    /// Creates an instance that can perform programmatic scrolling of its child scroll views.
    @inlinable
    public init(@ViewBuilder content: @escaping (ScrollViewProxy) -> Content) {
        self.content = content
    }

    public var body: some View {
        content(ScrollViewProxy())
    }
}

@available(*, unavailable)
extension ScrollViewReader: Sendable {}

// MARK: - ScrollViewProxy

/// A proxy value that supports programmatic scrolling of the scrollable views within a view
/// hierarchy.
@available(OpenSwiftUI_v2_0, *)
public struct ScrollViewProxy {
    init() {}

    /// Scans all scroll views contained by the proxy for the first with a child view with identifier
    /// `id`, and then scrolls to that view.
    public func scrollTo<ID>(_ id: ID, anchor: UnitPoint? = nil) where ID: Hashable {
        _openSwiftUIUnimplementedWarning()
    }
}

@available(*, unavailable)
extension ScrollViewProxy: Sendable {}
