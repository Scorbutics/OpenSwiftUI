//
//  ShapeBooleans.swift
//  OpenSwiftUICore
//
//  Written from the public interface (MIT).

public import OpenCoreGraphicsShims

@available(OpenSwiftUI_v5_0, *)
extension Shape {
    @_alwaysEmitIntoClient
    nonisolated public func intersection<T>(_ other: T, eoFill: Bool = false) -> some Shape where T: Shape {
        _ShapeIntersection(self, other, eoFill: eoFill)
    }

    @_alwaysEmitIntoClient
    nonisolated public func union<T>(_ other: T, eoFill: Bool = false) -> some Shape where T: Shape {
        _ShapeUnion(self, other, eoFill: eoFill)
    }

    @_alwaysEmitIntoClient
    nonisolated public func subtracting<T>(_ other: T, eoFill: Bool = false) -> some Shape where T: Shape {
        _ShapeSubtraction(self, other, eoFill: eoFill)
    }

    @_alwaysEmitIntoClient
    nonisolated public func symmetricDifference<T>(_ other: T, eoFill: Bool = false) -> some Shape where T: Shape {
        _ShapeSymmetricDifference(self, other, eoFill: eoFill)
    }

    @_alwaysEmitIntoClient
    nonisolated public func lineIntersection<T>(_ other: T, eoFill: Bool = false) -> some Shape where T: Shape {
        _ShapeLineIntersection(self, other, eoFill: eoFill)
    }

    @_alwaysEmitIntoClient
    nonisolated public func lineSubtraction<T>(_ other: T, eoFill: Bool = false) -> some Shape where T: Shape {
        _ShapeLineSubtraction(self, other, eoFill: eoFill)
    }
}

@available(OpenSwiftUI_v5_0, *)
@frozen
public struct _ShapeIntersection<T, U>: Shape where T: Shape, U: Shape {
    @usableFromInline
    internal var lhs: T
    @usableFromInline
    internal var rhs: U
    @usableFromInline
    internal var eoFill: Bool

    @_alwaysEmitIntoClient
    internal init(_ lhs: T, _ rhs: U, eoFill: Bool) {
        (self.lhs, self.rhs, self.eoFill) = (lhs, rhs, eoFill)
    }

    nonisolated public func path(in r: CGRect) -> Path {
        lhs.path(in: r).intersection(rhs.path(in: r), eoFill: eoFill)
    }

    /// The size of the shape operated on.
    nonisolated public func sizeThatFits(_ p: ProposedViewSize) -> CGSize {
        lhs.sizeThatFits(p)
    }

    public typealias AnimatableData = AnimatablePair<T.AnimatableData, U.AnimatableData>

    public var animatableData: AnimatableData {
        get { AnimatableData(lhs.animatableData, rhs.animatableData) }
        set {
            lhs.animatableData = newValue.first
            rhs.animatableData = newValue.second
        }
    }
}

@available(OpenSwiftUI_v5_0, *)
@frozen
public struct _ShapeUnion<T, U>: Shape where T: Shape, U: Shape {
    @usableFromInline
    internal var lhs: T
    @usableFromInline
    internal var rhs: U
    @usableFromInline
    internal var eoFill: Bool

    @_alwaysEmitIntoClient
    internal init(_ lhs: T, _ rhs: U, eoFill: Bool) {
        (self.lhs, self.rhs, self.eoFill) = (lhs, rhs, eoFill)
    }

    nonisolated public func path(in r: CGRect) -> Path {
        lhs.path(in: r).union(rhs.path(in: r), eoFill: eoFill)
    }

    /// The size of the shape operated on.
    nonisolated public func sizeThatFits(_ p: ProposedViewSize) -> CGSize {
        lhs.sizeThatFits(p)
    }

    public typealias AnimatableData = AnimatablePair<T.AnimatableData, U.AnimatableData>

    public var animatableData: AnimatableData {
        get { AnimatableData(lhs.animatableData, rhs.animatableData) }
        set {
            lhs.animatableData = newValue.first
            rhs.animatableData = newValue.second
        }
    }
}

@available(OpenSwiftUI_v5_0, *)
@frozen
public struct _ShapeSubtraction<T, U>: Shape where T: Shape, U: Shape {
    @usableFromInline
    internal var lhs: T
    @usableFromInline
    internal var rhs: U
    @usableFromInline
    internal var eoFill: Bool

    @_alwaysEmitIntoClient
    internal init(_ lhs: T, _ rhs: U, eoFill: Bool) {
        (self.lhs, self.rhs, self.eoFill) = (lhs, rhs, eoFill)
    }

    nonisolated public func path(in r: CGRect) -> Path {
        lhs.path(in: r).subtracting(rhs.path(in: r), eoFill: eoFill)
    }

    /// The size of the shape operated on.
    nonisolated public func sizeThatFits(_ p: ProposedViewSize) -> CGSize {
        lhs.sizeThatFits(p)
    }

    public typealias AnimatableData = AnimatablePair<T.AnimatableData, U.AnimatableData>

    public var animatableData: AnimatableData {
        get { AnimatableData(lhs.animatableData, rhs.animatableData) }
        set {
            lhs.animatableData = newValue.first
            rhs.animatableData = newValue.second
        }
    }
}

@available(OpenSwiftUI_v5_0, *)
@frozen
public struct _ShapeSymmetricDifference<T, U>: Shape where T: Shape, U: Shape {
    @usableFromInline
    internal var lhs: T
    @usableFromInline
    internal var rhs: U
    @usableFromInline
    internal var eoFill: Bool

    @_alwaysEmitIntoClient
    internal init(_ lhs: T, _ rhs: U, eoFill: Bool) {
        (self.lhs, self.rhs, self.eoFill) = (lhs, rhs, eoFill)
    }

    nonisolated public func path(in r: CGRect) -> Path {
        lhs.path(in: r).symmetricDifference(rhs.path(in: r), eoFill: eoFill)
    }

    /// The size of the shape operated on.
    nonisolated public func sizeThatFits(_ p: ProposedViewSize) -> CGSize {
        lhs.sizeThatFits(p)
    }

    public typealias AnimatableData = AnimatablePair<T.AnimatableData, U.AnimatableData>

    public var animatableData: AnimatableData {
        get { AnimatableData(lhs.animatableData, rhs.animatableData) }
        set {
            lhs.animatableData = newValue.first
            rhs.animatableData = newValue.second
        }
    }
}

@available(OpenSwiftUI_v5_0, *)
@frozen
public struct _ShapeLineIntersection<T, U>: Shape where T: Shape, U: Shape {
    @usableFromInline
    internal var lhs: T
    @usableFromInline
    internal var rhs: U
    @usableFromInline
    internal var eoFill: Bool

    @_alwaysEmitIntoClient
    internal init(_ lhs: T, _ rhs: U, eoFill: Bool) {
        (self.lhs, self.rhs, self.eoFill) = (lhs, rhs, eoFill)
    }

    nonisolated public func path(in r: CGRect) -> Path {
        lhs.path(in: r).lineIntersection(rhs.path(in: r), eoFill: eoFill)
    }

    /// The size of the shape operated on.
    nonisolated public func sizeThatFits(_ p: ProposedViewSize) -> CGSize {
        lhs.sizeThatFits(p)
    }

    public typealias AnimatableData = AnimatablePair<T.AnimatableData, U.AnimatableData>

    public var animatableData: AnimatableData {
        get { AnimatableData(lhs.animatableData, rhs.animatableData) }
        set {
            lhs.animatableData = newValue.first
            rhs.animatableData = newValue.second
        }
    }
}

@available(OpenSwiftUI_v5_0, *)
@frozen
public struct _ShapeLineSubtraction<T, U>: Shape where T: Shape, U: Shape {
    @usableFromInline
    internal var lhs: T
    @usableFromInline
    internal var rhs: U
    @usableFromInline
    internal var eoFill: Bool

    @_alwaysEmitIntoClient
    internal init(_ lhs: T, _ rhs: U, eoFill: Bool) {
        (self.lhs, self.rhs, self.eoFill) = (lhs, rhs, eoFill)
    }

    nonisolated public func path(in r: CGRect) -> Path {
        lhs.path(in: r).lineSubtraction(rhs.path(in: r), eoFill: eoFill)
    }

    /// The size of the shape operated on.
    nonisolated public func sizeThatFits(_ p: ProposedViewSize) -> CGSize {
        lhs.sizeThatFits(p)
    }

    public typealias AnimatableData = AnimatablePair<T.AnimatableData, U.AnimatableData>

    public var animatableData: AnimatableData {
        get { AnimatableData(lhs.animatableData, rhs.animatableData) }
        set {
            lhs.animatableData = newValue.first
            rhs.animatableData = newValue.second
        }
    }
}
