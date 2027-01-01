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
    /// Digits all as wide as one another (`monospacedDigit()`).
    package var monospacedDigit: Bool
    /// A ``Font/Width`` value: `0` is standard, below it narrower.
    package var width: CGFloat
    /// What the font's text style, or `leading(_:)`, puts between two lines of it, in points.
    package var styleLeading: CGFloat

    package init(
        pointSize: CGFloat,
        weight: CGFloat = 0,
        design: Font.Design? = nil,
        italic: Bool = false,
        familyName: String? = nil,
        emphasizedWeight: CGFloat? = nil,
        monospacedDigit: Bool = false,
        width: CGFloat = 0,
        styleLeading: CGFloat = 0
    ) {
        self.pointSize = pointSize
        self.weight = weight
        self.design = design
        self.italic = italic
        self.familyName = familyName
        self.emphasizedWeight = emphasizedWeight
        self.monospacedDigit = monospacedDigit
        self.width = width
        self.styleLeading = styleLeading
        super.init()
    }

    package func copy(
        pointSize: CGFloat? = nil,
        weight: CGFloat? = nil,
        italic: Bool? = nil,
        design: Font.Design? = nil,
        monospacedDigit: Bool? = nil,
        width: CGFloat? = nil,
        styleLeading: CGFloat? = nil
    ) -> CTFontDescriptor {
        CTFontDescriptor(
            pointSize: pointSize ?? self.pointSize,
            weight: weight ?? self.weight,
            design: design ?? self.design,
            italic: italic ?? self.italic,
            familyName: familyName,
            emphasizedWeight: emphasizedWeight,
            monospacedDigit: monospacedDigit ?? self.monospacedDigit,
            width: width ?? self.width,
            styleLeading: styleLeading ?? (pointSize.map { self.styleLeading * $0 / max(self.pointSize, 0.001) } ?? self.styleLeading)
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
        PlatformFontFace.face(
            weight: descriptor.weight, italic: descriptor.italic, familyName: descriptor.familyName,
            monospaced: descriptor.design == .monospaced
        )
    }

    /// The platform's system font's own metrics, where a table gives them (``SystemFontMetrics``).
    private var system: SystemFontMetrics? { descriptor.familyName == nil ? SystemFontMetrics.current : nil }

    /// The lines of a font another stands in for.
    private var lines: (ascent: CGFloat, descent: CGFloat)? { descriptor.familyName.flatMap { NamedSystemFont.drawn($0).lines } }

    /// Distance from the baseline to the top of the line, in points.
    package var ascent: CGFloat { (system?.ascent ?? lines?.ascent ?? face?.ascender ?? 0.8) * pointSize }

    /// Distance from the baseline to the bottom of the line, in points (positive).
    package var descent: CGFloat { (system?.descent ?? lines?.descent ?? face?.descender ?? 0.2) * pointSize }

    /// The line gap the font declares, in points: no line has it.
    package var leading: CGFloat { system != nil ? 0 : (face?.lineGap ?? 0) * pointSize }

    /// The height of a capital letter above the baseline, in points.
    package var capHeight: CGFloat { (system?.capHeight ?? face?.capHeight ?? 0.7) * pointSize }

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
        if let sized = SystemFontMetrics.sized(descriptor), !Self.isJoined(string) {
            var total: CGFloat = 0
            place(string, sized) { _, _, width in total += width }
            return total
        }
        guard let face else { return CGFloat(string.count) * pointSize * 0.5 }
        return own(face, string)
    }

    /// A word written from the right, whose letters join and take their order from the shaper: not set one by one.
    private static func isJoined(_ string: Substring) -> Bool {
        !string.utf8.allSatisfy { $0 < 0x80 } && string.unicodeScalars.contains(where: NonDarwinTextLayout.isWrittenFromTheRight)
    }

    /// The advance of `string` in a font face, or those it falls back to: an emoji's is iOS's.
    private func own(_ face: PlatformFontFace, _ string: Substring) -> CGFloat {
        face.pieces(of: string).reduce(0) { $0 + width($1) }
    }

    private func width(_ piece: (text: Substring, face: PlatformFontFace)) -> CGFloat {
        if !piece.face.isEmoji, piece.face !== face, piece.text.contains(where: PlatformFontFace.isEastAsian) {
            return piece.text.reduce(0) { total, character in
                total + pointSize * (PlatformFontFace.isEastAsian(character)
                    ? PlatformFontFace.eastAsianAdvance(at: pointSize) : piece.face.shapedAdvance(of: Substring(String(character))))
            }
        }
        guard piece.face.isEmoji else { return piece.face.shapedAdvance(of: piece.text) * pointSize }
        return CGFloat(piece.text.count) * PlatformFontFace.emojiAdvance(at: pointSize) * pointSize
    }

    /// Each character of `string` and the room it takes, kerned with the one before it.
    private func place(_ string: Substring, _ sized: SystemFontMetrics.Sized, _ body: (Character, _ kern: CGFloat, _ width: CGFloat) -> Void) {
        var previous: Character?
        for character in string {
            let kern = previous.map { sized.kern($0, character) } ?? 0
            let own = sized.advance(of: character) ?? face.map { self.own($0, Substring(String(character))) * sized.stretch } ?? 0.5 * pointSize
            body(character, kern, own + kern)
            previous = character
        }
    }

    /// `text` as it is drawn: cut where the font it is drawn from changes. `file` is that font's file,
    /// nil for the system font (which the renderer finds by the run's traits).
    /// A character with a measured advance is a piece of its own, in the middle of its room: `inset` is what is left
    /// before it (negative where the open font's is the wider). `stretch` is how much wider than the open font's its
    /// shape is, for a narrow or a wide font (`Font.Width`).
    package func pieces(of text: String) -> [(text: String, file: String?, width: CGFloat, inset: CGFloat, stretch: CGFloat)] {
        guard let face else { return [(text, nil, 0, 0, 1)] }
        let own = descriptor.familyName == nil && descriptor.design != .monospaced ? nil : face.path
        if let sized = SystemFontMetrics.sized(descriptor), !text.unicodeScalars.contains(RedactionGlyph.scalar), !Self.isJoined(Substring(text)) {
            var pieces: [(text: String, file: String?, width: CGFloat, inset: CGFloat, stretch: CGFloat)] = []
            place(Substring(text), sized) { character, kern, width in
                guard let piece = face.pieces(of: Substring(String(character))).first else { return }
                let stretch = piece.face.isEmoji ? 1 : sized.stretch
                let drawn = piece.face.shapedAdvance(of: piece.text) * pointSize * stretch
                pieces.append((String(piece.text), piece.face === face ? own : piece.face.path, width, kern + (width - kern - drawn) / 2, stretch))
            }
            return pieces
        }
        return face.pieces(of: Substring(text)).flatMap { piece -> [(text: String, file: String?, width: CGFloat, inset: CGFloat, stretch: CGFloat)] in
            guard piece.face.isEmoji || (piece.face !== face && piece.text.contains(where: PlatformFontFace.isEastAsian)) else { return [(String(piece.text), piece.face === face ? own : piece.face.path, width(piece), 0, 1)] }
            // Each in the middle of its room, as one with a measured advance.
            return piece.text.map { character in
                let one = Substring(String(character)), room = width((one, piece.face))
                return (String(character), piece.face.path, room, (room - piece.face.shapedAdvance(of: one) * pointSize) / 2, 1)
            }
        }
    }
}
#endif
