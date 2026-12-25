//
//  DropDelegate.swift
//  OpenSwiftUI
//
//  Audited for 6.5.4
//  Status: drags inside the app (DragSession.swift).

public import Foundation
#if (canImport(UniformTypeIdentifiers) && canImport(Darwin))
public import UniformTypeIdentifiers
#endif

// MARK: - DropInfo

/// The current state of a drop.
@available(OpenSwiftUI_v2_0, *)
@available(tvOS, unavailable)
@available(watchOS, unavailable)
public struct DropInfo {
    /// The location of the drag in the coordinate space of the drop view.
    public var location: CGPoint { _location }

    private var _location: CGPoint

    private var items: [DragItem]

    package init(location: CGPoint) {
        self.init(location: location, items: [])
    }

    init(location: CGPoint, items: [DragItem]) {
        _location = location
        self.items = items
    }

    /// What is dragged of these types.
    @_spi(Headless)
    public func items(of types: [String]) -> [DragItem] {
        items.filter { !Set($0.types).isDisjoint(with: types) }
    }

    /// Indicates whether at least one item conforms to at least one of the
    /// specified uniform type identifiers.
    @available(*, deprecated, message: "Provide `UTType`s as the `types` instead.")
    public func hasItemsConforming(to types: [String]) -> Bool { !items(of: types).isEmpty }

    #if (canImport(UniformTypeIdentifiers) && canImport(Darwin))
    public func hasItemsConforming(to contentTypes: [UTType]) -> Bool { false }
    #endif

    #if canImport(Darwin)
    @available(*, deprecated, message: "Provide `UTType`s as the `types` instead.")
    public func itemProviders(for types: [String]) -> [NSItemProvider] { [] }

    public func itemProviders(for contentTypes: [UTType]) -> [NSItemProvider] { [] }
    #endif
}

@available(*, unavailable)
extension DropInfo: Sendable {}

// MARK: - DropDelegate

/// An interface that you implement to interact with a drop operation in a
/// view modified to accept drops.
@available(OpenSwiftUI_v2_0, *)
@available(tvOS, unavailable)
@available(watchOS, unavailable)
@MainActor
@preconcurrency
public protocol DropDelegate {
    func validateDrop(info: DropInfo) -> Bool
    func performDrop(info: DropInfo) -> Bool
    func dropEntered(info: DropInfo)
    func dropUpdated(info: DropInfo) -> DropProposal?
    func dropExited(info: DropInfo)
}

@available(OpenSwiftUI_v2_0, *)
@available(tvOS, unavailable)
@available(watchOS, unavailable)
extension DropDelegate {
    public func validateDrop(info: DropInfo) -> Bool { true }
    public func dropEntered(info: DropInfo) {}
    public func dropUpdated(info: DropInfo) -> DropProposal? { nil }
    public func dropExited(info: DropInfo) {}
}

// MARK: - DropOperation

/// Operation types that determine how a drag and drop session resolves.
@available(OpenSwiftUI_v2_0, *)
@available(tvOS, unavailable)
@available(watchOS, unavailable)
public enum DropOperation: Hashable, Sendable {
    case cancel
    case forbidden
    case copy
    case move
}

// MARK: - DropProposal

/// The behavior of a drop.
@available(OpenSwiftUI_v2_0, *)
@available(tvOS, unavailable)
@available(watchOS, unavailable)
public struct DropProposal: Sendable {
    public let operation: DropOperation

    public init(operation: DropOperation) {
        self.operation = operation
    }
}

// MARK: - View.onDrop

@available(OpenSwiftUI_v2_0, *)
@available(tvOS, unavailable)
@available(watchOS, unavailable)
extension View {
    /// Defines the destination of a drag and drop operation using the
    /// behavior controlled by the delegate you provide.
    @available(*, deprecated, message: "Provide `UTType`s as the `supportedContentTypes` instead.")
    nonisolated public func onDrop(of supportedTypes: [String], delegate: any DropDelegate) -> some View {
        dropDestination(types: supportedTypes, delegate: delegate)
    }

    #if (canImport(UniformTypeIdentifiers) && canImport(Darwin))
    nonisolated public func onDrop(of supportedContentTypes: [UTType], delegate: any DropDelegate) -> some View {
        self
    }
    #endif
}
