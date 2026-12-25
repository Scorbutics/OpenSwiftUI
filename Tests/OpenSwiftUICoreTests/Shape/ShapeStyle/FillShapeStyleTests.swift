//
//  FillShapeStyleTests.swift
//  OpenSwiftUICoreTests

@testable import OpenSwiftUICore
import Testing

struct FillShapeStyleTests {
    /// iOS's overlay fills, one a level (UIKit's documented systemFill family).
    @Test(arguments: [(0, Color.primarySystemFill), (1, .secondarySystemFill), (2, .tertiarySystemFill), (3, .quaternarySystemFill), (4, .quaternarySystemFill)])
    func eachLevelIsAFainterFill(level: Int, expected: Color) {
        let environment = EnvironmentValues()
        var shape = _ShapeStyle_Shape(operation: .fallbackColor(level: level), environment: environment)
        FillShapeStyle()._apply(to: &shape)
        guard case let .color(color) = shape.result else {
            Issue.record("Expected a fill color")
            return
        }
        #expect(color.resolve(in: environment) == expected.resolve(in: environment))
    }
}
