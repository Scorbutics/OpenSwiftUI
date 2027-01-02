//
//  HeadlessLook.swift
//  OpenSwiftUICore
//
//  Status: OpenSwiftUI addition. Which iOS the headless engine looks like: 18, or 26 with its larger rows, round
//  controls and bars of glass. Measured from motu's TwentySix (ios-apps-26 runs, Xcode 26.6, iOS 26.5, an iPhone 17 Pro).

#if !canImport(Darwin)
import Foundation

@_spi(Headless)
public enum _HeadlessLook {
    /// Whether controls and bars look as iOS 26 draws them: `OPENSWIFTUI_IOS` says from which version the app is run.
    /// To be set before anything is drawn.
    nonisolated(unsafe) public static var isGlass: Bool = {
        guard let version = ProcessInfo.processInfo.environment["OPENSWIFTUI_IOS"], let major = Int(version.prefix { $0 != "." }) else { return false }
        return major >= 26
    }()

    /// What of the two is this look's.
    @inlinable
    public static func pick<T>(_ before: @autoclosure () -> T, glass: @autoclosure () -> T) -> T {
        isGlass ? glass() : before()
    }
}
#endif
