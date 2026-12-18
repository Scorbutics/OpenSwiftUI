//
//  TransformedShapes.swift
//  OpenSwiftUICore
//
//  Written from the public interface and observed outputs (MIT).

public import OpenCoreGraphicsShims

// MARK: - OffsetShape

/// A shape with a translation offset transform applied to it.
@available(OpenSwiftUI_v1_0, *)
@frozen
public struct OffsetShape<Content>: Shape where Content: Shape {
    public var shape: Content
    public var offset: CGSize

    @inlinable
    public init(shape: Content, offset: CGSize) {
        self.shape = shape
        self.offset = offset
    }

    nonisolated public func path(in rect: CGRect) -> Path {
        shape.path(in: rect).offsetBy(dx: offset.width, dy: offset.height)
    }

    @available(OpenSwiftUI_v3_0, *)
    nonisolated public static var role: ShapeRole { Content.role }

    @available(OpenSwiftUI_v5_0, *)
    nonisolated public var layoutDirectionBehavior: LayoutDirectionBehavior {
        shape.layoutDirectionBehavior
    }

    public typealias AnimatableData = AnimatablePair<Content.AnimatableData, CGSize.AnimatableData>

    public var animatableData: AnimatableData {
        get { AnimatableData(shape.animatableData, offset.animatableData) }
        set {
            shape.animatableData = newValue.first
            offset.animatableData = newValue.second
        }
    }
}

@available(OpenSwiftUI_v1_0, *)
extension OffsetShape: InsettableShape where Content: InsettableShape {
    @inlinable
    public func inset(by amount: CGFloat) -> OffsetShape<Content.InsetShape> {
        shape.inset(by: amount).offset(offset)
    }
}

// MARK: - ScaledShape

/// A shape with a scale transform applied to it.
@available(OpenSwiftUI_v1_0, *)
@frozen
public struct ScaledShape<Content>: Shape where Content: Shape {
    public var shape: Content
    public var scale: CGSize
    public var anchor: UnitPoint

    @inlinable
    public init(shape: Content, scale: CGSize, anchor: UnitPoint = .center) {
        self.shape = shape
        self.scale = scale
        self.anchor = anchor
    }

    nonisolated public func path(in rect: CGRect) -> Path {
        let ax = rect.origin.x + anchor.x * rect.size.width
        let ay = rect.origin.y + anchor.y * rect.size.height
        let t = CGAffineTransform(
            a: scale.width, b: 0, c: 0, d: scale.height,
            tx: ax - ax * scale.width, ty: ay - ay * scale.height
        )
        return shape.path(in: rect).applying(t)
    }

    @available(OpenSwiftUI_v3_0, *)
    nonisolated public static var role: ShapeRole { Content.role }

    @available(OpenSwiftUI_v5_0, *)
    nonisolated public var layoutDirectionBehavior: LayoutDirectionBehavior {
        shape.layoutDirectionBehavior
    }

    public typealias AnimatableData = AnimatablePair<
        Content.AnimatableData,
        AnimatablePair<CGSize.AnimatableData, UnitPoint.AnimatableData>
    >

    public var animatableData: AnimatableData {
        get { AnimatableData(shape.animatableData, AnimatablePair(scale.animatableData, anchor.animatableData)) }
        set {
            shape.animatableData = newValue.first
            scale.animatableData = newValue.second.first
            anchor.animatableData = newValue.second.second
        }
    }
}

// MARK: - RotatedShape

/// A shape with a rotation transform applied to it.
@available(OpenSwiftUI_v1_0, *)
@frozen
public struct RotatedShape<Content>: Shape where Content: Shape {
    public var shape: Content
    public var angle: Angle
    public var anchor: UnitPoint

    @inlinable
    public init(shape: Content, angle: Angle, anchor: UnitPoint = .center) {
        self.shape = shape
        self.angle = angle
        self.anchor = anchor
    }

    nonisolated public func path(in rect: CGRect) -> Path {
        let ax = rect.origin.x + anchor.x * rect.size.width
        let ay = rect.origin.y + anchor.y * rect.size.height
        let c = CGFloat(cos(angle.radians)), s = CGFloat(sin(angle.radians))
        // translate(a) · rotate(θ) · translate(-a)
        let t = CGAffineTransform(
            a: c, b: s, c: -s, d: c,
            tx: ax - (ax * c - ay * s), ty: ay - (ax * s + ay * c)
        )
        return shape.path(in: rect).applying(t)
    }

    @available(OpenSwiftUI_v3_0, *)
    nonisolated public static var role: ShapeRole { Content.role }

    @available(OpenSwiftUI_v5_0, *)
    nonisolated public var layoutDirectionBehavior: LayoutDirectionBehavior {
        shape.layoutDirectionBehavior
    }

    public typealias AnimatableData = AnimatablePair<
        Content.AnimatableData,
        AnimatablePair<Angle.AnimatableData, UnitPoint.AnimatableData>
    >

    public var animatableData: AnimatableData {
        get { AnimatableData(shape.animatableData, AnimatablePair(angle.animatableData, anchor.animatableData)) }
        set {
            shape.animatableData = newValue.first
            angle.animatableData = newValue.second.first
            anchor.animatableData = newValue.second.second
        }
    }
}

@available(OpenSwiftUI_v1_0, *)
extension RotatedShape: InsettableShape where Content: InsettableShape {
    @inlinable
    public func inset(by amount: CGFloat) -> RotatedShape<Content.InsetShape> {
        shape.inset(by: amount).rotation(angle, anchor: anchor)
    }
}

// MARK: - TransformedShape

/// A shape with an affine transform applied to it.
@available(OpenSwiftUI_v1_0, *)
@frozen
public struct TransformedShape<Content>: Shape where Content: Shape {
    public var shape: Content
    public var transform: CGAffineTransform

    @inlinable
    public init(shape: Content, transform: CGAffineTransform) {
        self.shape = shape
        self.transform = transform
    }

    nonisolated public func path(in rect: CGRect) -> Path {
        shape.path(in: rect).applying(transform)
    }

    @available(OpenSwiftUI_v3_0, *)
    nonisolated public static var role: ShapeRole { Content.role }

    @available(OpenSwiftUI_v5_0, *)
    nonisolated public var layoutDirectionBehavior: LayoutDirectionBehavior {
        shape.layoutDirectionBehavior
    }

    public typealias AnimatableData = Content.AnimatableData

    public var animatableData: AnimatableData {
        get { shape.animatableData }
        set { shape.animatableData = newValue }
    }
}

// MARK: - Shape transform modifiers

@available(OpenSwiftUI_v1_0, *)
extension Shape {
    @inlinable
    public func offset(_ offset: CGSize) -> OffsetShape<Self> {
        OffsetShape(shape: self, offset: offset)
    }

    @inlinable
    public func offset(_ offset: CGPoint) -> OffsetShape<Self> {
        OffsetShape(shape: self, offset: CGSize(width: offset.x, height: offset.y))
    }

    @inlinable
    public func offset(x: CGFloat = 0, y: CGFloat = 0) -> OffsetShape<Self> {
        OffsetShape(shape: self, offset: .init(width: x, height: y))
    }

    @inlinable
    public func scale(x: CGFloat = 1, y: CGFloat = 1, anchor: UnitPoint = .center) -> ScaledShape<Self> {
        ScaledShape(shape: self, scale: CGSize(width: x, height: y), anchor: anchor)
    }

    @inlinable
    public func scale(_ scale: CGFloat, anchor: UnitPoint = .center) -> ScaledShape<Self> {
        self.scale(x: scale, y: scale, anchor: anchor)
    }

    @inlinable
    public func rotation(_ angle: Angle, anchor: UnitPoint = .center) -> RotatedShape<Self> {
        RotatedShape(shape: self, angle: angle, anchor: anchor)
    }

    @inlinable
    public func transform(_ transform: CGAffineTransform) -> TransformedShape<Self> {
        TransformedShape(shape: self, transform: transform)
    }
}
