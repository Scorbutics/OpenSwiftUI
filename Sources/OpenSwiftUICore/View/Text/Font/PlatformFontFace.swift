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
    package static func face(weight: CGFloat, italic: Bool, familyName: String?) -> PlatformFontFace? {
        let path: String?
        if italic, let italicPath = getenv("OPENSWIFTUI_FONT_ITALIC") {
            path = String(cString: italicPath)
        } else if let regularPath = getenv("OPENSWIFTUI_FONT") {
            path = String(cString: regularPath)
        } else {
            path = installedFont
        }
        guard let path else { return nil }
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

    /// The advance of `string` once shaped (ligatures and kerning applied), in em.
    package func advance(of string: Substring) -> CGFloat {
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
    #endif
}
#endif
