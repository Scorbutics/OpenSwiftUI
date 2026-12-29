//
//  LuminanceToAlphaEffect.swift
//  OpenSwiftUICore
//
//  Written from the public interface (MIT).

public import Foundation

// MARK: - _LuminanceToAlphaEffect

@available(OpenSwiftUI_v1_0, *)
@frozen
public struct _LuminanceToAlphaEffect: RendererEffect, Equatable {
    @inlinable
    nonisolated public init() {}

    package func effectValue(size: CGSize) -> DisplayList.Effect {
        .filter(.luminanceToAlpha)
    }

    public typealias AnimatableData = EmptyAnimatableData

    public typealias Body = Never
}

@available(*, unavailable)
extension _LuminanceToAlphaEffect: Sendable {}

// MARK: - View + luminanceToAlpha

@available(OpenSwiftUI_v1_0, *)
extension View {
    /// Adds a luminance to alpha effect to this view: what is dark becomes clear, and what is bright opaque.
    @inlinable
    nonisolated public func luminanceToAlpha() -> some View {
        modifier(_LuminanceToAlphaEffect())
    }
}
