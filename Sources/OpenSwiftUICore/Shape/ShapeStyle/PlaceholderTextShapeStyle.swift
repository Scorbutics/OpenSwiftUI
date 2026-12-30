//
//  PlaceholderTextShapeStyle.swift
//  OpenSwiftUICore
//
//  Status: Complete

@available(OpenSwiftUI_v5_0, *)
extension ShapeStyle where Self == PlaceholderTextShapeStyle {
    /// A style appropriate for placeholder text.
    ///
    /// On iOS, visionOS, and tvOS, this style is the system's placeholder text color.
    public static var placeholder: PlaceholderTextShapeStyle { .init() }
}

/// A style appropriate for placeholder text.
///
/// You can also use ``ShapeStyle/placeholder`` to construct this style.
@available(OpenSwiftUI_v5_0, *)
public struct PlaceholderTextShapeStyle: ShapeStyle {
    /// Creates a new placeholder text shape style instance.
    public init() {}

    /// UIKit's `placeholderText`: 30 % of the label's colour.
    public func resolve(in environment: EnvironmentValues) -> Color {
        environment.colorScheme == .dark
            ? Color(.sRGB, red: 235 / 255, green: 235 / 255, blue: 245 / 255, opacity: 0.3)
            : Color(.sRGB, red: 60 / 255, green: 60 / 255, blue: 67 / 255, opacity: 0.3)
    }
}
