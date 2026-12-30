//
//  NamedSystemFont.swift
//  OpenSwiftUICore
//
//  Status: Non-Darwin only. CoreText has these fonts on Apple platforms.

#if !(canImport(CoreText) && canImport(Darwin))
package import Foundation

/// A font iOS comes with, asked for by its name (`Font.custom("HelveticaNeue-Bold", size: 14)`). Those fonts are not
/// open: what stands in is the open font made to the same widths where there is one (Liberation, for Arial, Helvetica,
/// Times and Courier), else the system font, in the weight and slant the name says. A name iOS has no font for is the
/// system font at its regular weight, as on iOS.
package struct NamedSystemFont {
    /// The family that stands in; nil: the system font.
    package var family: String?
    package var design: Font.Design?
    package var weight: CGFloat
    package var isItalic: Bool

    /// Arial Rounded, drawn in Liberation Sans on lines of its own height (motu's recording of EasyCrypto, run 51589440962:
    /// 16.33 at 14 points and 25.67 at 22, the words as wide as the bold's).
    private static let rounded = "Liberation Sans, rounded"

    /// Courier, drawn in Liberation Mono (Courier New's twin, as wide) on lines of its own height: as high as its size, the
    /// baseline 37⅔ of 50 below the top (motu's recording of ClockApp, run 51936490132).
    private static let courier = "Liberation Mono, Courier"

    /// The font a family is drawn in, and how high its lines are above and below the baseline (in em) when not as that font's.
    package static func drawn(_ family: String) -> (family: String, lines: (ascent: CGFloat, descent: CGFloat)?) {
        switch family {
        case rounded: ("Liberation Sans", (0.946, 0.211))
        case courier: ("Liberation Mono", (0.754, 0.246))
        default: (family, nil)
        }
    }

    /// The families as iOS names them, without spaces: how each is drawn.
    private static let families: [(prefix: String, family: String?, design: Font.Design?)] = [
        ("ArialRoundedMT", rounded, nil),
        ("Arial", "Liberation Sans", nil), ("Helvetica", "Liberation Sans", nil),
        ("TimesNewRoman", "Liberation Serif", nil), ("Georgia", "Liberation Serif", nil),
        ("Palatino", "Liberation Serif", nil), ("Baskerville", "Liberation Serif", nil),
        ("AmericanTypewriter", nil, nil), ("Didot", "Liberation Serif", nil),
        ("CourierNew", "Liberation Mono", nil), ("Courier", courier, nil), ("Menlo", nil, .monospaced),
        ("Avenir", nil, nil), ("Futura", nil, nil), ("GillSans", nil, nil), ("Verdana", nil, nil),
        ("TrebuchetMS", nil, nil), ("Optima", nil, nil), ("AppleSDGothicNeo", nil, nil), ("PingFang", nil, nil),
        ("Hiragino", nil, nil), ("Kohinoor", nil, nil),
    ]

    /// The words of a font's name that say its weight, the longer before those they hold.
    private static let weights: [(word: String, weight: Font.Weight)] = [
        ("ultralight", .ultraLight), ("semibold", .semibold), ("demibold", .semibold), ("extrabold", .heavy), ("condensedblack", .black),
        ("thin", .thin), ("light", .light), ("medium", .medium), ("heavy", .heavy), ("black", .black), ("bold", .bold),
    ]

    /// The open fonts, where Linux installs them.
    package static let files: [String] = ["Sans", "Serif", "Mono"].flatMap { family in
        ["Regular", "Bold"].map { "/usr/share/fonts/truetype/liberation/Liberation\(family)-\($0).ttf" }
    }

    package init?(_ name: String) {
        let joined = name.replacingOccurrences(of: " ", with: "")
        // In any case, as iOS finds them (ClockApp asks for "courier").
        let style = joined.lowercased()
        guard let known = Self.families.first(where: { style.hasPrefix($0.prefix.lowercased()) }) else { return nil }
        let isInstalled = known.family.map { PlatformFontFace.appFont(named: $0, weight: 0) != nil } ?? false
        design = known.design
        weight = Self.weights.first { style.contains($0.word) }?.weight.value ?? 0
        // The open twins are regular and bold only: a hairline (HelveticaNeue-UltraLight) looks more like the system font's.
        family = isInstalled && weight > Font.Weight.light.value ? known.family : nil
        isItalic = style.contains("italic") || style.contains("oblique")
    }
}
#endif
