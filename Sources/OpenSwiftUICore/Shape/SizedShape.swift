//
//  SizedShape.swift
//  OpenSwiftUICore
//
//  Status: WIP. A shape that makes its path in a rect of a given size, placed in the rect it is given
//  at its anchor (top-leading when none is given), as `Shape.size(_:)` is documented. Its layout is the
//  shape's: filling it still takes the frame it is offered (motu oracle: a 20×10 rectangle sized in a
//  60×30 frame draws at the frame's top leading corner; anchored at the centre, in its middle).

public import OpenCoreGraphicsShims

// MARK: - _SizedShape

@available(OpenSwiftUI_v1_0, *)
public struct _SizedShape<S>: Shape where S: Shape {
    public var shape: S

    public var size: CGSize

    /// Where the sized rect sits in the rect the shape is given (a unit point).
    var anchor: UnitPoint

    public init(shape: S, size: CGSize) {
        self.init(shape: shape, size: size, anchor: .topLeading)
    }

    init(shape: S, size: CGSize, anchor: UnitPoint) {
        self.shape = shape
        self.size = size
        self.anchor = anchor
    }

    nonisolated public func path(in rect: CGRect) -> Path {
        let origin = CGPoint(
            x: rect.minX + (rect.width - size.width) * anchor.x,
            y: rect.minY + (rect.height - size.height) * anchor.y
        )
        return shape.path(in: CGRect(origin: origin, size: size))
    }

    @available(OpenSwiftUI_v3_0, *)
    nonisolated public static var role: ShapeRole {
        S.role
    }

    @available(OpenSwiftUI_v5_0, *)
    nonisolated public var layoutDirectionBehavior: LayoutDirectionBehavior {
        shape.layoutDirectionBehavior
    }

    public typealias AnimatableData = AnimatablePair<S.AnimatableData, CGSize.AnimatableData>

    public var animatableData: AnimatableData {
        get { AnimatablePair(shape.animatableData, size.animatableData) }
        set {
            shape.animatableData = newValue.first
            size.animatableData = newValue.second
        }
    }
}

// MARK: - Shape + size

@available(OpenSwiftUI_v1_0, *)
extension Shape {
    /// Returns a new version of self representing the same shape, but that will ask it to create its
    /// path from a rect of `size`. This does not affect the layout properties of any views created
    /// from the shape (e.g. by filling it).
    @inlinable
    nonisolated public func size(_ size: CGSize) -> some Shape {
        _SizedShape(shape: self, size: size)
    }

    /// Returns a new version of self representing the same shape, but that will ask it to create its
    /// path from a rect of size `(width, height)`.
    @inlinable
    nonisolated public func size(width: CGFloat, height: CGFloat) -> some Shape {
        size(CGSize(width: width, height: height))
    }

    /// Returns a new version of self representing the same shape, but that will ask it to create its
    /// path from a rect of `size`, placed at `anchor` in the rect it is given.
    @available(OpenSwiftUI_v5_0, *)
    nonisolated public func size(_ size: CGSize, anchor: UnitPoint) -> some Shape {
        _SizedShape(shape: self, size: size, anchor: anchor)
    }

    @available(OpenSwiftUI_v5_0, *)
    nonisolated public func size(width: CGFloat, height: CGFloat, anchor: UnitPoint) -> some Shape {
        size(CGSize(width: width, height: height), anchor: anchor)
    }
}
