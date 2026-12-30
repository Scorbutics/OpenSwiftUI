//
//  PlatformFontFace.swift
//  OpenSwiftUICore
//
//  Status: Non-Darwin only. CoreText answers these questions on Apple platforms.

#if !(canImport(CoreText) && canImport(Darwin))
package import Foundation
#if canImport(CHarfBuzz)
import CHarfBuzz
#endif

/// A font file loaded at one weight, measuring text in em units (multiply by the point size).
///
/// Which file: `OPENSWIFTUI_FONT` (and `OPENSWIFTUI_FONT_ITALIC`) when set, otherwise the first of
/// ``PlatformFontFace/searchPaths`` that exists. A variable font is set to the requested weight on its
/// `wght` axis; a static font is used at the weight it has.
///
/// The fonts an app brings (iOS: `UIAppFonts` in its Info.plist) are the files `OPENSWIFTUI_FONTS`
/// lists, separated by colons, found by the names inside them; a file added to the list as the app runs
/// (Core Text's `CTFontManagerRegisterFontsForURL`) is found from then on. A character a font has no glyph for is
/// taken from the first of ``PlatformFontFace/fallbackPaths`` that has one, as CoreText cascades to
/// Apple's emoji and CJK fonts; those are not open, so the fallbacks are the open ones Linux installs.
package final class PlatformFontFace: @unchecked Sendable {
    package let path: String
    /// Above the baseline, below it (positive) and between lines, in em.
    package let ascender: CGFloat
    package let descender: CGFloat
    package let lineGap: CGFloat
    /// The height of a capital letter above the baseline, in em (OS/2's, else the font's own fallback).
    package let capHeight: CGFloat

    #if canImport(CHarfBuzz)
    private let font: OpaquePointer
    private let unitsPerEm: CGFloat
    #endif

    /// The first of these that exists is the font when `OPENSWIFTUI_FONT` is not set.
    package static let searchPaths: [String] = [
        "/usr/share/fonts/truetype/inter/InterVariable.ttf",
        "/usr/share/fonts/opentype/inter/InterVariable.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf",
    ]

    /// The first of ``searchPaths`` that exists, looked for once.
    private static let installedFont: String? = searchPaths.first { FileManager.default.fileExists(atPath: $0) }

    /// Fonts for the characters the text's own font has not (`OPENSWIFTUI_FONT_FALLBACK` lists others).
    package static let fallbackPaths: [String] = {
        if let listed = ProcessInfo.processInfo.environment["OPENSWIFTUI_FONT_FALLBACK"] {
            return listed.split(separator: ":").map(String.init)
        }
        return [
            "/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf",
            "/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc",
            "/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc",
            "/usr/share/fonts/truetype/droid/DroidSansFallbackFull.ttf",
            "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
        ].filter { FileManager.default.fileExists(atPath: $0) }
    }()

    /// How wide an emoji is on iOS, in em: less as it grows (motu's recordings of open-habit, run 51474481705, and maby,
    /// run 51936490132: 23 points at 17, 30 at 26, 32 at 28, 38 at 34, 75 at 70, 86 at 80).
    private static let emojiAdvances: [(size: CGFloat, advance: CGFloat)] = [(17, 23), (26, 30), (28, 32), (34, 38), (70, 75), (80, 86)]

    /// How wide a Chinese, Japanese or Korean character is on iOS, in points, at a size: less than its em as it grows
    /// (motu's recordings of an-app-from-scratch, run 52689017566: 17 at 17, 32 at 34; of Connect-4, run 52720735771: 26⅔ at 28).
    private static let eastAsianAdvances: [(size: CGFloat, advance: CGFloat)] = [(17, 17), (28, 26 + 2.0 / 3), (34, 32)]

    package static func eastAsianAdvance(at size: CGFloat) -> CGFloat { advance(at: size, in: eastAsianAdvances) }

    package static func isEastAsian(_ character: Character) -> Bool {
        switch character.unicodeScalars.first!.value {
        case 0x2E80 ... 0x9FFF, 0xAC00 ... 0xD7A3, 0xF900 ... 0xFAFF, 0xFE30 ... 0xFE4F, 0xFF00 ... 0xFF60, 0x20000 ... 0x3FFFF: true
        default: false
        }
    }

    package static func emojiAdvance(at size: CGFloat) -> CGFloat { advance(at: size, in: emojiAdvances) }

    /// The advance at `size` between those measured, in em.
    private static func advance(at size: CGFloat, in measured: [(size: CGFloat, advance: CGFloat)]) -> CGFloat {
        let first = measured[0], last = measured[measured.count - 1]
        guard size > first.size else { return first.advance / first.size }
        guard size < last.size else { return last.advance / last.size }
        let next = measured.firstIndex { $0.size >= size }!
        let (a, b) = (measured[next - 1], measured[next])
        return (a.advance + (b.advance - a.advance) * (size - a.size) / (b.size - a.size)) / size
    }

    /// Whether the font is the one emoji are drawn from.
    package var isEmoji: Bool { path.hasSuffix("/NotoColorEmoji.ttf") }

    private struct Key: Hashable {
        var path: String
        var weight: CGFloat
    }

    nonisolated(unsafe) private static var cache: [Key: PlatformFontFace] = [:]
    private static let lock = NSLock()

    /// The face for these traits, or `nil` when no font file is available (text then measures with
    /// an approximation, as before there were faces).
    ///
    /// Text measurement asks for a face for every run it measures: the font variables are read with
    /// `getenv` (not `ProcessInfo.environment`, which copies the whole environment into a dictionary
    /// at every call: most of a long list's first layout), and the search paths are looked through once.
    package static func face(weight: CGFloat, italic: Bool, familyName: String?, monospaced: Bool = false) -> PlatformFontFace? {
        let path: String?
        // An open font of one width for the monospaced design, its regular file and its bold one (a colon between).
        if monospaced, familyName == nil, let listed = getenv("OPENSWIFTUI_FONT_MONOSPACED") {
            let files = String(cString: listed).split(separator: ":").map(String.init)
            if let file = weight >= Font.Weight.semibold.value ? files.last : files.first {
                return face(path: file, weight: weight)
            }
        }
        if let familyName, let appPath = appFont(named: familyName, weight: weight, italic: italic) {
            path = appPath
        } else if italic, let italicPath = getenv("OPENSWIFTUI_FONT_ITALIC") {
            path = String(cString: italicPath)
        } else if let regularPath = getenv("OPENSWIFTUI_FONT") {
            path = String(cString: regularPath)
        } else {
            path = installedFont
        }
        guard let path else { return nil }
        return face(path: path, weight: weight)
    }

    private static func face(path: String, weight: CGFloat) -> PlatformFontFace? {
        let key = Key(path: path, weight: weight)
        lock.lock()
        defer { lock.unlock() }
        if let face = cache[key] {
            return face
        }
        let face = PlatformFontFace(path: path, weight: weight)
        cache[key] = face
        return face
    }

    /// CSS weight (100 to 900) for a ``Font/Weight`` value, between the standard weights linearly.
    package static func cssWeight(_ weight: CGFloat) -> CGFloat {
        let stops: [(CGFloat, CGFloat)] = [
            (-0.8, 100), (-0.6, 200), (-0.4, 300), (0, 400), (0.23, 500),
            (0.3, 600), (0.4, 700), (0.56, 800), (0.62, 900),
        ]
        if weight <= stops[0].0 { return stops[0].1 }
        for (lower, upper) in zip(stops, stops.dropFirst()) where weight <= upper.0 {
            let t = (weight - lower.0) / (upper.0 - lower.0)
            return lower.1 + t * (upper.1 - lower.1)
        }
        return stops[stops.count - 1].1
    }

    #if canImport(CHarfBuzz)
    private struct AppFont {
        var path: String
        /// Its PostScript and full names, and its families.
        var names: Set<String>
        var families: Set<String>
        var cssWeight: CGFloat
        var isItalic: Bool
    }

    /// The app's fonts as last listed: read again when the list changes, as an app may register one as it runs.
    nonisolated(unsafe) private static var listedFonts: (list: String, fonts: [AppFont])?
    private static let listLock = NSLock()

    private static var appFonts: [AppFont] {
        let listed = getenv("OPENSWIFTUI_FONTS").map { String(cString: $0) } ?? ""
        return listLock.withLock {
            if let listedFonts, listedFonts.list == listed { return listedFonts.fonts }
            let fonts = fonts(listed: listed)
            listedFonts = (listed, fonts)
            return fonts
        }
    }

    private static func fonts(listed: String) -> [AppFont] {
        let brought = listed.split(separator: ":").map(String.init)
        let open = NamedSystemFont.files.filter { FileManager.default.fileExists(atPath: $0) }
        return (brought + open).compactMap { path in
            guard let blob = hb_blob_create_from_file_or_fail(path) else { return nil }
            let face = hb_face_create(blob, 0)
            hb_blob_destroy(blob)
            defer { hb_face_destroy(face) }
            func name(_ id: UInt32) -> String? {
                var size: UInt32 = 256
                var buffer = [CChar](repeating: 0, count: Int(size))
                guard hb_ot_name_get_utf8(face, hb_ot_name_id_t(id), nil, &size, &buffer) > 0 else { return nil }
                return String(cString: buffer)
            }
            let font = hb_font_create(face)
            defer { hb_font_destroy(font) }
            // Name ids: 1 and 16 the family, 4 the full name, 6 the PostScript name.
            return AppFont(
                path: path,
                names: Set([4, 6].compactMap(name)),
                families: Set([1, 16].compactMap(name)),
                cssWeight: CGFloat(hb_style_get_value(font, HB_STYLE_TAG_WEIGHT)),
                isItalic: hb_style_get_value(font, HB_STYLE_TAG_ITALIC) > 0
            )
        }
    }

    /// The file of the app's font of this name: a font's own name, else the family's font nearest in weight, of
    /// those upright (or italic, when it is asked) if it has any (the recording of plantly, run 52244870549:
    /// `Font.custom("Kollektif")` is the family's regular, its italic beside it).
    package static func appFont(named name: String, weight: CGFloat, italic: Bool = false) -> String? {
        let name = NamedSystemFont.drawn(name).family
        // A regular font's full name is its family's: that is the family, any weight of it.
        if let font = appFonts.first(where: { $0.names.contains(name) && !$0.families.contains(name) }) { return font.path }
        let css = cssWeight(weight)
        func distance(_ font: AppFont) -> (Int, CGFloat) { (font.isItalic == italic ? 0 : 1, abs(font.cssWeight - css)) }
        return appFonts.filter { $0.families.contains(name) }.min { distance($0) < distance($1) }?.path
    }

    /// Whether the font has a glyph for every scalar of `character` that needs one. An emoji (presented
    /// as one) is the emoji font's, whatever glyph a text font has for it.
    private func has(_ character: Character) -> Bool {
        var glyph: hb_codepoint_t = 0
        for scalar in character.unicodeScalars {
            if scalar.value == 0xFE0F { return false }
            if scalar.properties.isDefaultIgnorableCodePoint || scalar.properties.isWhitespace || scalar.value < 0x20 { continue }
            if hb_font_get_nominal_glyph(font, scalar.value, &glyph) == 0 { return false }
        }
        return true
    }

    /// `string` cut into runs of one font each: this one, or the fallback that has the characters.
    package func pieces(of string: Substring) -> [(text: Substring, face: PlatformFontFace)] {
        // Most text is the font's own.
        if string.utf8.allSatisfy({ $0 < 0x80 }) { return [(string, self)] }
        var pieces: [(text: Substring, face: PlatformFontFace)] = []
        var start = string.startIndex
        var current: PlatformFontFace?
        for index in string.indices {
            let character = string[index]
            var face = self
            if !has(character) {
                let emoji = character.unicodeScalars.contains { $0.value == 0xFE0F }
                let fallbacks = Self.fallbackPaths.lazy.compactMap { Self.face(path: $0, weight: 0) }
                // An emoji's selector is not a glyph: what is before it is looked for.
                face = fallbacks.first { $0.has(emoji ? Character(String(character.unicodeScalars.first!)) : character) } ?? self
            }
            if let current, current !== face {
                pieces.append((string[start ..< index], current))
                start = index
            }
            current = face
        }
        if let current { pieces.append((string[start...], current)) }
        return pieces
    }

    private init?(path: String, weight: CGFloat) {
        let blob = hb_blob_create_from_file_or_fail(path)
        guard let blob else { return nil }
        let face = hb_face_create(blob, 0)
        hb_blob_destroy(blob)
        let font = hb_font_create(face)!
        let upem = hb_face_get_upem(face)
        hb_face_destroy(face)
        hb_font_set_scale(font, Int32(upem), Int32(upem))
        // 'wght': ignored by a static font, which has no such axis.
        var variation = hb_variation_t(tag: 0x7767_6874, value: Float(Self.cssWeight(weight)))
        hb_font_set_variations(font, &variation, 1)
        var extents = hb_font_extents_t()
        hb_font_get_h_extents(font, &extents)
        let em = CGFloat(upem)
        self.path = path
        self.font = font
        self.unitsPerEm = em
        self.ascender = CGFloat(extents.ascender) / em
        self.descender = CGFloat(-extents.descender) / em
        self.lineGap = CGFloat(extents.line_gap) / em
        var capHeight: hb_position_t = 0
        hb_ot_metrics_get_position_with_fallback(font, HB_OT_METRICS_TAG_CAP_HEIGHT, &capHeight)
        self.capHeight = CGFloat(capHeight) / em
    }

    deinit {
        hb_font_destroy(font)
    }

    /// The advance of `string` once shaped (ligatures and kerning applied), in em, what this font has
    /// no glyph for in the font it falls back to.
    package func advance(of string: Substring) -> CGFloat {
        pieces(of: string).reduce(0) { $0 + $1.face.shapedAdvance(of: $1.text) }
    }

    package func shapedAdvance(of string: Substring) -> CGFloat {
        guard !string.isEmpty else { return 0 }
        let buffer = hb_buffer_create()
        defer { hb_buffer_destroy(buffer) }
        String(string).withCString { text in
            hb_buffer_add_utf8(buffer, text, -1, 0, -1)
        }
        hb_buffer_guess_segment_properties(buffer)
        hb_shape(font, buffer, nil, 0)
        var count: UInt32 = 0
        guard let positions = hb_buffer_get_glyph_positions(buffer, &count) else { return 0 }
        var total: Int64 = 0
        for index in 0 ..< Int(count) {
            total += Int64(positions[index].x_advance)
        }
        return CGFloat(total) / unitsPerEm
    }
    #else
    private init?(path: String, weight: CGFloat) {
        nil
    }

    package func advance(of string: Substring) -> CGFloat {
        CGFloat(string.count) * 0.5
    }

    package func shapedAdvance(of string: Substring) -> CGFloat { advance(of: string) }

    package func pieces(of string: Substring) -> [(text: Substring, face: PlatformFontFace)] { [(string, self)] }

    package static func appFont(named name: String, weight: CGFloat, italic: Bool = false) -> String? { nil }
    #endif
}
#endif
