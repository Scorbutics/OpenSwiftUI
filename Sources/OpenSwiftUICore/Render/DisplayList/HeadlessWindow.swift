//
//  HeadlessWindow.swift
//  OpenSwiftUICore
//
//  Status: OpenSwiftUI addition. The window a headless renderer's view is in, as a platform's
//  containers see it: a navigation stack lays its bar out under the window's status bar and insets
//  its content by the window's safe area, even where the hosting view gives its own content no safe
//  area (as UIKit's navigation controller does inside a hosting controller without safe area
//  regions).

public import Foundation

/// The window around a headless renderer's view, in the renderer's coordinates (its origin is the
/// window's).
@_spi(Headless)
public struct _HeadlessWindow: Equatable, Sendable {
    /// The window's size, in points.
    public var size: CGSize
    /// The window's safe area insets.
    public var safeArea: EdgeInsets
    /// Where the status bar ends, from the window's top: where a navigation bar begins.
    public var statusBarHeight: CGFloat

    public init(size: CGSize, safeArea: EdgeInsets, statusBarHeight: CGFloat) {
        self.size = size
        self.safeArea = safeArea
        self.statusBarHeight = statusBarHeight
    }
}

private struct HeadlessWindowKey: EnvironmentKey {
    static var defaultValue: _HeadlessWindow? { nil }
}

@_spi(Headless)
extension EnvironmentValues {
    /// The window the view is in, when the renderer knows it.
    public var _headlessWindow: _HeadlessWindow? {
        get { self[HeadlessWindowKey.self] }
        set { self[HeadlessWindowKey.self] = newValue }
    }
}
