//
//  Rotation3DEffect.swift
//  OpenSwiftUICore
//
//  Audited for 6.5.4
//  Status: Complete

public import OpenQuartzCoreShims

// MARK: - RotationEffect

@available(OpenSwiftUI_v1_0, *)
@frozen
public struct _Rotation3DEffect: GeometryEffect, Equatable {
    public var angle: Angle

    public var axis: (x: CGFloat, y: CGFloat, z: CGFloat)

    public var anchor: UnitPoint

    public var anchorZ: CGFloat

    public var perspective: CGFloat

    @_alwaysEmitIntoClient
    public init(
        angle: Angle,
        axis: (x: CGFloat, y: CGFloat, z: CGFloat),
        anchor: UnitPoint = .center,
        anchorZ: CGFloat = 0,
        perspective: CGFloat = 1
    ) {
        self.angle = angle
        self.axis = axis
        self.anchor = anchor
        self.anchorZ = anchorZ
        self.perspective = perspective
    }

    package struct Data {
        package var angle: Angle
        package var axis: (x: CGFloat, y: CGFloat, z: CGFloat)
        package var anchor: (x: CGFloat, y: CGFloat, z: CGFloat)
        package var perspective: CGFloat
        package var flipWidth: CGFloat

        package init() {
            angle = .zero
            axis = (.zero, .zero, .zero)
            anchor = (.zero, .zero, .zero)
            perspective = .zero
            flipWidth = .nan
        }

        package init(_ effect: _Rotation3DEffect, size: CGSize, layoutDirection: LayoutDirection = .leftToRight) {
            let m = max(size.width, size.height)
            angle = effect.angle
            axis = effect.axis
            let f = layoutDirection == .rightToLeft ? size.width : .nan
            let s = effect.anchor.in(size)
            anchor = (s.x, s.y, effect.anchorZ)
            perspective = m / effect.perspective
            flipWidth = f
        }

        package var transform: ProjectionTransform {
            #if canImport(Darwin)
            let i = CATransform3DIdentity
            let t1 = CATransform3DTranslate(i, anchor.x, anchor.y, anchor.z)
            var p = i
            p.m34 = -1 / perspective
            let r = CATransform3DRotate(CATransform3DConcat(p, t1), angle.radians, axis.x, axis.y, axis.z)
            let t2 = CATransform3DTranslate(r, -anchor.x, -anchor.y, -anchor.z)
            var transform = ProjectionTransform(t2)
            #else
            // The same product written out: OpenCoreGraphics' CATransform3DConcat multiplies in the other order,
            // which loses the perspective.
            var transform = projected
            #endif
            if flipWidth.isFinite {
                let base = ProjectionTransform(
                    m11: -1, m12: 0, m13: 0,
                    m21: 0, m22: 1, m23: 0,
                    m31: flipWidth, m32: 0, m33: 1
                )
                transform = base.concatenating(transform).concatenating(base)
            }
            return transform
        }

        #if !canImport(Darwin)
        /// A point moved so that the anchor is the origin, turned about the axis, seen in perspective and moved back.
        private var projected: ProjectionTransform {
            let length = (axis.x * axis.x + axis.y * axis.y + axis.z * axis.z).squareRoot()
            guard length > 0 else { return ProjectionTransform() }
            let x = axis.x / length, y = axis.y / length, z = axis.z / length
            let c = CGFloat(cos(angle.radians)), s = CGFloat(sin(angle.radians)), k = 1 - c
            // Where each axis of the view goes, as (x, y, w): w is 1 less the depth over the perspective's.
            func row(_ to: (CGFloat, CGFloat, CGFloat)) -> (CGFloat, CGFloat, CGFloat) {
                let w = perspective.isFinite && perspective != 0 ? -to.2 / perspective : 0
                return (to.0 + w * anchor.x, to.1 + w * anchor.y, w)
            }
            let right = row((c + x * x * k, x * y * k + z * s, x * z * k - y * s))
            let down = row((x * y * k - z * s, c + y * y * k, y * z * k + x * s))
            let near = row((x * z * k + y * s, y * z * k - x * s, c + z * z * k))
            func from(_ path: KeyPath<(CGFloat, CGFloat, CGFloat), CGFloat>) -> CGFloat {
                -anchor.x * right[keyPath: path] - anchor.y * down[keyPath: path] - anchor.z * near[keyPath: path]
            }
            return ProjectionTransform(
                m11: right.0, m12: right.1, m13: right.2,
                m21: down.0, m22: down.1, m23: down.2,
                m31: from(\.0) + anchor.x, m32: from(\.1) + anchor.y, m33: from(\.2) + 1
            )
        }
        #endif
    }

    public func effectValue(size: CGSize) -> ProjectionTransform {
        let data = Data(self, size: size)
        return data.transform
    }

    public typealias AnimatableData = AnimatablePair<
        Angle.AnimatableData,
        AnimatablePair<
            CGFloat,
            AnimatablePair<
                CGFloat,
                AnimatablePair<
                    CGFloat,
                    AnimatablePair<
                        UnitPoint.AnimatableData,
                        AnimatablePair<
                            CGFloat,
                            CGFloat
                        >
                    >
                >
            >
        >
    >

    public var animatableData: _Rotation3DEffect.AnimatableData {
        get {
            .init(
                angle.animatableData,
                .init(
                    axis.x.animatableData,
                    .init(
                        axis.y.animatableData,
                        .init(
                            axis.z.animatableData,
                            .init(
                                anchor.animatableData,
                                .init(
                                    anchorZ.animatableData,
                                    perspective.animatableData
                                )
                            )
                        )
                    )
                )
            )
        }
        set {
            angle.animatableData = newValue.first
            axis.x.animatableData = newValue.second.first
            axis.y.animatableData = newValue.second.second.first
            axis.z.animatableData = newValue.second.second.second.first
            anchor.animatableData = newValue.second.second.second.second.first
            anchorZ.animatableData = newValue.second.second.second.second.second.first
            perspective.animatableData = newValue.second.second.second.second.second.second
        }
    }

    public static func == (lhs: _Rotation3DEffect, rhs: _Rotation3DEffect) -> Bool {
        lhs.angle == rhs.angle &&
        lhs.axis == rhs.axis &&
        lhs.anchor == rhs.anchor &&
        lhs.anchorZ == rhs.anchorZ &&
        lhs.perspective == rhs.perspective
    }
}

extension _Rotation3DEffect.Data: ProtobufMessage {
    package func encode(to encoder: inout ProtobufEncoder) throws {
        encoder.doubleField(1, angle.radians)
        encoder.floatField(2, Float(axis.x))
        encoder.floatField(3, Float(axis.y))
        encoder.floatField(4, Float(axis.z))
        encoder.cgFloatField(5, anchor.x)
        encoder.cgFloatField(6, anchor.y)
        encoder.cgFloatField(7, anchor.z)
        encoder.cgFloatField(8, perspective)
        var flipWidth = flipWidth
        if flipWidth.isInfinite || flipWidth.isNaN {
            flipWidth = .zero
        }
        encoder.cgFloatField(9, flipWidth)
    }

    package init(from decoder: inout ProtobufDecoder) throws {
        var data = _Rotation3DEffect.Data()
        while let field = try decoder.nextField() {
            switch field.tag {
            case 1: data.angle = try .init(radians: decoder.doubleField(field))
            case 2: data.axis.x = try CGFloat(decoder.floatField(field))
            case 3: data.axis.y = try CGFloat(decoder.floatField(field))
            case 4: data.axis.z = try CGFloat(decoder.floatField(field))
            case 5: data.anchor.x = try decoder.cgFloatField(field)
            case 6: data.anchor.y = try decoder.cgFloatField(field)
            case 7: data.anchor.z = try decoder.cgFloatField(field)
            case 8: data.perspective = try decoder.cgFloatField(field)
            case 9: data.flipWidth = try decoder.cgFloatField(field)
            default: try decoder.skipField(field)
            }
        }
        self = data
    }
}
