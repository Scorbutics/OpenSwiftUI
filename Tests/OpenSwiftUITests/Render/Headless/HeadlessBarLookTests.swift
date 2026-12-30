//
//  HeadlessBarLookTests.swift
//  OpenSwiftUITests

#if !canImport(Darwin)
import Foundation
@_spi(Headless) @testable import OpenSwiftUI
@testable import OpenSwiftUICore
import Testing

@MainActor
struct HeadlessBarLookTests {
    /// xkcd's title is in the font its app gives every bar (motu's run 52649427181).
    @Test
    func aTitleHasTheFontOfTheBarsAppearance() throws {
        func height() throws -> CGFloat {
            let renderer = _HeadlessRenderer(rootView: AnyView(NavigationStack { Text("Beside").navigationTitle("Comics") }), width: 402, height: 874, scale: 1)
            return try #require(renderer.renderFrame(after: 0).items.first { $0.text == "Comics" }).frame[3]
        }
        let own = try height()
        _HeadlessNavigationBar.look = { _ in .init(largeTitleFont: .system(size: 20)) }
        defer { _HeadlessNavigationBar.look = { _ in .init() } }
        #expect(try height() < own * 0.75)
    }

    @Test
    func aSpringsInterpolatingAnimationIsItsNumbers() {
        let spring = Spring(duration: 0.62, bounce: 0.04)
        #expect(Animation.interpolatingSpring(spring, initialVelocity: 2)
            == .interpolatingSpring(mass: spring.mass, stiffness: spring.stiffness, damping: spring.damping, initialVelocity: 2))
    }

    @Test
    func aPlaceholderIsThirtyPercentOfTheLabel() {
        #expect(PlaceholderTextShapeStyle().resolve(in: EnvironmentValues()) == Color(.sRGB, red: 60 / 255, green: 60 / 255, blue: 67 / 255, opacity: 0.3))
    }
}
#endif
