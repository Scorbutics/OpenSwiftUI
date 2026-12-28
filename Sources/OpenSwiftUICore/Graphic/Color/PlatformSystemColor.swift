//
//  PlatformSystemColor.swift
//  OpenSwiftUICore
//
//  UIKit's system colours that SwiftUI has no name for, where there is no UIKit (Linux): the names
//  UIColor's documentation lists, with the light and dark values in circulation for them (the grays are
//  in the Human Interface Guidelines; the grouped background is the oracle's, 242, 242, 247). The others
//  are not yet read from the oracle.
//  New code, MIT.

#if !canImport(Darwin)
extension Color {
    /// A colour that is another in the dark: what a platform's dynamic colour, asked for each, is as a colour.
    @_spi(Headless)
    public init(_light light: Color, dark: Color) {
        self.init(provider: SchemeColor(light: light, dark: dark))
    }

    /// The colour UIKit gives a system name (`systemGray5`, `separator`), following the color scheme; nil
    /// for a name it does not have.
    @_spi(Headless)
    public init?(platformSystemName name: String) {
        #if !(canImport(Darwin) && OPENSWIFTUI_LINK_COREUI)
        // A background is a step lighter in a dark sheet.
        if name.hasSuffix("Background"), let color = Color(_headlessSystem: name) { self = color; return }
        #endif
        guard let value = PlatformSystemColor.values[name] else { return nil }
        self.init(provider: value)
    }
}

struct PlatformSystemColor: ColorProvider {
    var light: SIMD4<Float>
    var dark: SIMD4<Float>

    /// 0–255 components and an opacity.
    private init(_ light: (Float, Float, Float), _ dark: (Float, Float, Float), _ lightOpacity: Float = 1, _ darkOpacity: Float = 1) {
        self.light = SIMD4(light.0 / 255, light.1 / 255, light.2 / 255, lightOpacity)
        self.dark = SIMD4(dark.0 / 255, dark.1 / 255, dark.2 / 255, darkOpacity)
    }

    func resolve(in environment: EnvironmentValues) -> Color.Resolved {
        let c = environment.colorScheme == .dark ? dark : light
        return Color.Resolved(colorSpace: .sRGB, red: c.x, green: c.y, blue: c.z, opacity: c.w)
    }

    static let values: [String: PlatformSystemColor] = [
        "systemGray2": .init((174, 174, 178), (99, 99, 102)),
        "systemGray3": .init((199, 199, 204), (72, 72, 74)),
        "systemGray4": .init((209, 209, 214), (58, 58, 60)),
        "systemGray5": .init((229, 229, 234), (44, 44, 46)),
        "systemGray6": .init((242, 242, 247), (28, 28, 30)),
        "systemBackground": .init((255, 255, 255), (0, 0, 0)),
        "secondarySystemBackground": .init((242, 242, 247), (28, 28, 30)),
        "tertiarySystemBackground": .init((255, 255, 255), (44, 44, 46)),
        "systemGroupedBackground": .init((242, 242, 247), (0, 0, 0)),
        "secondarySystemGroupedBackground": .init((255, 255, 255), (28, 28, 30)),
        "tertiarySystemGroupedBackground": .init((242, 242, 247), (44, 44, 46)),
        "separator": .init((60, 60, 67), (84, 84, 88), 0.29, 0.6),
        "opaqueSeparator": .init((198, 198, 200), (56, 56, 58)),
        "systemFill": .init((120, 120, 128), (120, 120, 128), 0.2, 0.36),
        "secondarySystemFill": .init((120, 120, 128), (120, 120, 128), 0.16, 0.32),
        "tertiarySystemFill": .init((118, 118, 128), (118, 118, 128), 0.12, 0.24),
        "quaternarySystemFill": .init((116, 116, 128), (118, 118, 128), 0.08, 0.18),
        "tertiaryLabel": .init((60, 60, 67), (235, 235, 245), 0.3, 0.3),
        "quaternaryLabel": .init((60, 60, 67), (235, 235, 245), 0.18, 0.16),
        "placeholderText": .init((60, 60, 67), (235, 235, 245), 0.3, 0.3),
        "link": .init((0, 122, 255), (9, 132, 255)),
        "lightText": .init((255, 255, 255), (255, 255, 255), 0.6, 0.6),
        "darkText": .init((0, 0, 0), (0, 0, 0)),
    ]
}
#endif

private struct SchemeColor: ColorProvider {
    var light: Color
    var dark: Color

    func resolve(in environment: EnvironmentValues) -> Color.Resolved {
        (environment.colorScheme == .dark ? dark : light).resolve(in: environment)
    }
}
