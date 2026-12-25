//
//  ColorInvertEffect.swift
//  OpenSwiftUICore
//
//  Written from the public interface and documentation of SwiftUI (MIT).
//  Status: Complete

package import Foundation

// MARK: - _ColorInvertEffect

@available(OpenSwiftUI_v1_0, *)
@frozen
@MainActor
@preconcurrency
public struct _ColorInvertEffect: RendererEffect, Equatable {
    @inlinable
    nonisolated public init() {}

    package func effectValue(size: CGSize) -> DisplayList.Effect {
        .filter(.colorInvert)
    }
}

// MARK: - View + colorInvert

@available(OpenSwiftUI_v1_0, *)
extension View {
    /// Inverts the colors in this view.
    ///
    /// The `colorInvert()` modifier inverts all of the colors in a view so that
    /// each color displays as its complementary color. For example, blue
    /// converts to yellow, and white converts to black.
    ///
    /// - Returns: A view that inverts its colors.
    @inlinable
    nonisolated public func colorInvert() -> some View {
        modifier(_ColorInvertEffect())
    }
}
