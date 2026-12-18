//
//  ColorGradient.swift
//  OpenSwiftUICore
//
//  Status: WIP. The gradient's shape is measured, its exact colours are not: the oracle shows one
//  only behind a text's glyphs (Color.blue.gradient filling "Lab"), where the comparison does not
//  look.

@available(OpenSwiftUI_v4_0, *)
extension Color {
    /// A standard gradient for the color: a lighter tint of it at the top, the color itself at
    /// the bottom.
    public var gradient: AnyGradient {
        AnyGradient(provider: ColorGradientProvider(color: self))
    }
}

private struct ColorGradientProvider: GradientProvider {
    var color: Color

    /// How far toward white the top is, in sRGB: about what the oracle's system blue gradient reads
    /// at the top of a text it fills.
    static let lightening: Float = 0.2

    func resolve(in environment: EnvironmentValues) -> ResolvedGradient {
        let base = color.resolve(in: environment)
        func lighter(_ component: Float) -> Float { component + (1 - component) * Self.lightening }
        let top = Color.Resolved(
            red: lighter(base.red),
            green: lighter(base.green),
            blue: lighter(base.blue),
            opacity: base.opacity
        )
        return ResolvedGradient(stops: [
            .init(color: top, location: 0),
            .init(color: base, location: 1),
        ])
    }

    func fallbackColor(in environment: EnvironmentValues) -> Color? {
        color
    }
}
