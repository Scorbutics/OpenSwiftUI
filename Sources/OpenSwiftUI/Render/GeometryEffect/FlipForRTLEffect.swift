//
//  FlipForRTLEffect.swift
//  OpenSwiftUI
//
//  Status: Complete

public import OpenSwiftUICore

// MARK: - _FlipForRTLEffect

@available(OpenSwiftUI_v1_0, *)
@frozen
public struct _FlipForRTLEffect: EnvironmentalModifier, Equatable {
    public var isEnabled: Bool

    @inlinable
    public init(isEnabled: Bool) {
        self.isEnabled = isEnabled
    }

    public func resolve(in environment: EnvironmentValues) -> _ScaleEffect {
        let flips = isEnabled && environment.layoutDirection == .rightToLeft
        return _ScaleEffect(scale: CGSize(width: flips ? -1 : 1, height: 1))
    }
}

// MARK: - View + flipsForRightToLeftLayoutDirection

@available(OpenSwiftUI_v1_0, *)
extension View {
    /// Sets whether this view mirrors its contents horizontally when the
    /// layout direction is right-to-left.
    ///
    /// - Parameter enabled: A Boolean value that indicates whether this view
    ///   should have its content flipped horizontally when the layout
    ///   direction is right-to-left.
    ///
    /// - Returns: A view that conditionally mirrors its contents horizontally
    ///   when the layout direction is right-to-left.
    @inlinable
    nonisolated public func flipsForRightToLeftLayoutDirection(_ enabled: Bool) -> some View {
        modifier(_FlipForRTLEffect(isEnabled: enabled))
    }
}
