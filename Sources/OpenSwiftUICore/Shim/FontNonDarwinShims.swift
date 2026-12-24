//
//  FontNonDarwinShims.swift
//  OpenSwiftUICore

#if !(canImport(CoreText) && canImport(Darwin))
public import Foundation

// MARK: - CTFontDescriptor

/// What a font is asked to be, where CoreText is not available: the traits ``Font`` resolves to.
public class CTFontDescriptor: CFCompatObject {
    package var pointSize: CGFloat
    /// A ``Font/Weight`` value: `0` is regular, `0.3` semibold, `0.4` bold.
    package var weight: CGFloat
    package var design: Font.Design?
    package var italic: Bool
    /// A family asked for by name (`Font.custom`), or `nil` for the system font.
    package var familyName: String?
    /// The weight the bold trait gives this font, where its text style says (``Font/TextStyle/emphasizedWeight``).
    package var emphasizedWeight: CGFloat?

    package init(
        pointSize: CGFloat,
        weight: CGFloat = 0,
        design: Font.Design? = nil,
        italic: Bool = false,
        familyName: String? = nil,
        emphasizedWeight: CGFloat? = nil
    ) {
        self.pointSize = pointSize
        self.weight = weight
        self.design = design
        self.italic = italic
        self.familyName = familyName
        self.emphasizedWeight = emphasizedWeight
        super.init()
    }

    package func copy(
        pointSize: CGFloat? = nil,
        weight: CGFloat? = nil,
        italic: Bool? = nil
    ) -> CTFontDescriptor {
        CTFontDescriptor(
            pointSize: pointSize ?? self.pointSize,
            weight: weight ?? self.weight,
            design: design,
            italic: italic ?? self.italic,
            familyName: familyName,
            emphasizedWeight: emphasizedWeight
        )
    }
}

// MARK: - CTFont

/// A font at one size, where CoreText is not available. Its metrics come from the face
/// ``PlatformFontFace`` loads for its traits.
public class CTFont: CFCompatObject {
    package let descriptor: CTFontDescriptor

    package init(descriptor: CTFontDescriptor) {
        self.descriptor = descriptor
        super.init()
    }

    /// The body font: 17 points, regular.
    public override convenience init() {
        self.init(descriptor: CTFontDescriptor(pointSize: 17))
    }

    package var pointSize: CGFloat { descriptor.pointSize }

    package var face: PlatformFontFace? {
        PlatformFontFace.face(weight: descriptor.weight, italic: descriptor.italic, familyName: descriptor.familyName)
    }

    /// Distance from the baseline to the top of the line, in points.
    package var ascent: CGFloat { (face?.ascender ?? 0.8) * pointSize }

    /// Distance from the baseline to the bottom of the line, in points (positive).
    package var descent: CGFloat { (face?.descender ?? 0.2) * pointSize }

    /// The line gap the font declares, in points: no line has it.
    package var leading: CGFloat { (face?.lineGap ?? 0) * pointSize }

    /// The height of a capital letter above the baseline, in points.
    package var capHeight: CGFloat { (face?.capHeight ?? 0.7) * pointSize }

    /// The height of one line: ascent and descent.
    package var lineHeight: CGFloat { ascent + descent }

    /// The advance of `string` set in this font, in points. The placeholder redaction glyph
    /// (``RedactionGlyph``) is the system's, whatever the font: its advance is its own.
    package func advance(of string: Substring) -> CGFloat {
        let redacted = string.unicodeScalars.reduce(0) { $0 + ($1 == RedactionGlyph.scalar ? 1 : 0) }
        if redacted > 0 {
            let rest = String(string.unicodeScalars.filter { $0 != RedactionGlyph.scalar })
            return CGFloat(redacted) * RedactionGlyph.advance(pointSize: pointSize)
                + (rest.isEmpty ? 0 : advance(of: Substring(rest)))
        }
        guard let face else { return CGFloat(string.count) * pointSize * 0.5 }
        return face.advance(of: string) * pointSize
    }

    /// `text` as it is drawn: cut where the font it is drawn from changes. `file` is that font's file,
    /// nil for the system font (which the renderer finds by the run's traits).
    package func pieces(of text: String) -> [(text: String, file: String?, width: CGFloat)] {
        guard let face else { return [(text, nil, 0)] }
        let own = descriptor.familyName == nil ? nil : face.path
        return face.pieces(of: Substring(text)).map { piece in
            (String(piece.text), piece.face === face ? own : piece.face.path, piece.face.shapedAdvance(of: piece.text) * pointSize)
        }
    }
}
#endif
