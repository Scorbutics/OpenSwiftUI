//
//  ContainerRelativeSize.swift
//  OpenSwiftUICore
//
//  Status: OpenSwiftUI addition. The size `containerRelativeFrame` is a part of.

package import Foundation

private struct ContainerRelativeSizeKey: EnvironmentKey {
    static var defaultValue: CGSize { CGSize(width: CGFloat.infinity, height: .infinity) }
}

extension EnvironmentValues {
    /// The size of the nearest container (a scroll view's viewport, a navigation stack's content, the window)
    /// less its safe area; infinite along an axis where it is not known.
    package var containerRelativeSize: CGSize {
        get { self[ContainerRelativeSizeKey.self] }
        set { self[ContainerRelativeSizeKey.self] = newValue }
    }
}
