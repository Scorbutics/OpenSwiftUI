//
//  AnyShape.swift
//  OpenSwiftUICore
//
//  Written from the public interface and documentation of SwiftUI (MIT).
//

public import Foundation

/// A type-erased shape value.
@available(OpenSwiftUI_v4_0, *)
@frozen
public struct AnyShape: Shape, @unchecked Sendable {
    var storage: AnyShapeBox

    /// Create an any shape instance from a shape.
    public init<S>(_ shape: S) where S: Shape { storage = ShapeBox(shape) }

    nonisolated public func path(in rect: CGRect) -> Path { storage.path(in: rect) }

    nonisolated public func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize { storage.sizeThatFits(proposal) }

    public typealias AnimatableData = _AnyAnimatableData

    public var animatableData: AnimatableData {
        get { storage.animatableData }
        set { storage = storage.withAnimatableData(newValue) }
    }
}

@usableFromInline
class AnyShapeBox {
    func path(in rect: CGRect) -> Path { .init() }
    func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize { .zero }
    var animatableData: _AnyAnimatableData { .zero }
    func withAnimatableData(_ data: _AnyAnimatableData) -> AnyShapeBox { self }
}

@available(*, unavailable)
extension AnyShapeBox: Sendable {}

private final class ShapeBox<S: Shape>: AnyShapeBox {
    let shape: S
    init(_ shape: S) { self.shape = shape }
    override func path(in rect: CGRect) -> Path { shape.path(in: rect) }
    override func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize { shape.sizeThatFits(proposal) }
    override var animatableData: _AnyAnimatableData { _AnyAnimatableData(shape) }
    override func withAnimatableData(_ data: _AnyAnimatableData) -> AnyShapeBox {
        var copy = shape
        data.update(&copy)
        return ShapeBox(copy)
    }
}
