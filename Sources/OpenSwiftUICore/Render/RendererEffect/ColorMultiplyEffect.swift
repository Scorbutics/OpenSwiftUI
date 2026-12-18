//
//  ColorMultiplyEffect.swift
//  OpenSwiftUICore
//
//  Written from the public interface (MIT).

public import Foundation

// MARK: - _ColorMultiplyEffect

@available(OpenSwiftUI_v1_0, *)
@frozen
public struct _ColorMultiplyEffect: EnvironmentalModifier, Equatable {
    public var color: Color

    @inlinable
    nonisolated public init(color: Color) {
        self.color = color
    }

    public func resolve(in environment: EnvironmentValues) -> _Resolved {
        _Resolved(color: color.resolve(in: environment))
    }

    @available(OpenSwiftUI_v4_0, *)
    public static var _requiresMainThread: Bool { false }

    @usableFromInline
    internal var _requiresMainThread: Bool { false }

    public struct _Resolved: RendererEffect {
        package var color: Color.Resolved

        public typealias AnimatableData = AnimatablePair<Float, AnimatablePair<Float, AnimatablePair<Float, Float>>>

        public var animatableData: AnimatableData {
            get { color.animatableData }
            set { color.animatableData = newValue }
        }

        package func effectValue(size: CGSize) -> DisplayList.Effect {
            .filter(.colorMultiply(color))
        }

        public typealias Body = Never
    }

    nonisolated public static func == (a: _ColorMultiplyEffect, b: _ColorMultiplyEffect) -> Bool {
        a.color == b.color
    }

    public typealias Body = Never

    public typealias ResolvedModifier = _Resolved
}

@available(*, unavailable)
extension _ColorMultiplyEffect: Sendable {}

@available(*, unavailable)
extension _ColorMultiplyEffect._Resolved: Sendable {}

// MARK: - View + colorMultiply

@available(OpenSwiftUI_v1_0, *)
extension View {
    /// Adds a color multiplication effect to this view.
    @inlinable
    nonisolated public func colorMultiply(_ color: Color) -> some View {
        modifier(_ColorMultiplyEffect(color: color))
    }
}
