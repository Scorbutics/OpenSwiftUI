//
//  SystemFontMetrics.swift
//  OpenSwiftUICore
//
//  Status: Non-Darwin only. CoreText answers these questions on Apple platforms.

#if !(canImport(CoreText) && canImport(Darwin))
package import Foundation

/// How wide the platform's system font sets each character and how tall it makes a line, where text is drawn in an
/// open font instead: text then takes the room, and wraps where, it does on the platform.
///
/// The table is the file `OPENSWIFTUI_FONT_METRICS` names (motu's oracle/metrics: what iOS answers, by public calls,
/// for widths and lines; no outline). Without one the open font's own metrics are used, as the oracle's cases need: they
/// are drawn in the open font on both sides. Widths are in ten-thousandths of the point size.
package struct SystemFontMetrics: Decodable {
    package struct Face: Decodable {
        var design: String
        var weight: CGFloat
        var italic: Bool
        /// The sizes `advances` are measured at, each a row in the order of `characters`.
        var sizes: [CGFloat]
        var advances: [[CGFloat]]
        /// What every advance has more than at the first of `sizes`, by size, below it; and than at the last, above it.
        var tracking: [[CGFloat]]
        var display: [[CGFloat]]
        /// A digit's advance where all have one (`monospacedDigit`), at 17 and at 28.
        var digit: [CGFloat]?
        /// The ``Font/Width`` of a narrow or a wide font, whose rows may stop short of `characters`.
        var width: CGFloat?
    }

    package struct Kerns: Decodable {
        var weight: CGFloat
        var size: CGFloat
        var pairs: [String: CGFloat]
    }

    var characters: String
    package var ascent: CGFloat
    package var descent: CGFloat
    package var capHeight: CGFloat
    var faces: [Face]
    var kerns: [Kerns]
    /// A text style's point size and the leading between its lines, by dynamic type size.
    var styles: [String: [String: [CGFloat]]]

    /// The table, read when first used; tests may set their own.
    nonisolated(unsafe) package static var current: SystemFontMetrics? = {
        guard let path = ProcessInfo.processInfo.environment["OPENSWIFTUI_FONT_METRICS"], !path.isEmpty else { return nil }
        do {
            return try load(path: path)
        } catch {
            Log.externalWarning("OPENSWIFTUI_FONT_METRICS (\(path)) is not a table of font metrics: \(error)")
            return nil
        }
    }() {
        didSet {
            lock.lock()
            fonts = [:]
            lock.unlock()
        }
    }

    package static func load(path: String) throws -> SystemFontMetrics {
        try JSONDecoder().decode(Self.self, from: Data(contentsOf: URL(fileURLWithPath: path)))
    }

    /// The leading between two lines of `style`'s text, in points.
    package func leading(of style: Font.TextStyle, _ dynamicTypeSize: DynamicTypeSize) -> CGFloat? {
        styles["\(style)"]?["\(dynamicTypeSize)"]?.last
    }

    // MARK: - One font

    /// A font at one size, its advances in points.
    package final class Sized: @unchecked Sendable {
        /// By scalar; `nil` where the table has none.
        fileprivate let advances: [UInt32: CGFloat]
        private let kerns: [UInt64: CGFloat]
        /// How much wider the font's letters are than its standard width's.
        package let stretch: CGFloat

        fileprivate init(advances: [UInt32: CGFloat], kerns: [UInt64: CGFloat], stretch: CGFloat) {
            self.stretch = stretch
            self.advances = advances
            self.kerns = kerns
        }

        package func advance(of character: Character) -> CGFloat? {
            let scalars = character.unicodeScalars
            guard let first = scalars.first, scalars.index(after: scalars.startIndex) == scalars.endIndex else { return nil }
            return advances[first.value]
        }

        /// What the pair is set closer (negative) or further than its two advances.
        package func kern(_ a: Character, _ b: Character) -> CGFloat {
            guard let x = a.unicodeScalars.first, let y = b.unicodeScalars.first else { return 0 }
            return kerns[Self.pair(x, y)] ?? 0
        }

        fileprivate static func pair(_ a: Unicode.Scalar, _ b: Unicode.Scalar) -> UInt64 {
            UInt64(a.value) << 32 | UInt64(b.value)
        }
    }

    private struct Key: Hashable {
        var size: CGFloat
        var weight: CGFloat
        var design: Font.Design?
        var italic: Bool
        var monospacedDigit: Bool
        var width: CGFloat
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var fonts: [Key: Sized] = [:]

    /// The table's font for `descriptor`; `nil` for a font asked for by name, and where there is no table.
    package static func sized(_ descriptor: CTFontDescriptor) -> Sized? {
        guard descriptor.familyName == nil, let table = current else { return nil }
        let key = Key(
            size: descriptor.pointSize, weight: descriptor.weight, design: descriptor.design,
            italic: descriptor.italic, monospacedDigit: descriptor.monospacedDigit,
            width: descriptor.width
        )
        lock.lock()
        defer { lock.unlock() }
        if let font = fonts[key] { return font }
        guard let font = table.make(key) else { return nil }
        // A bound: a size that animates makes one font a frame.
        if fonts.count >= 256 { fonts = [:] }
        fonts[key] = font
        return font
    }

    private func make(_ key: Key) -> Sized? {
        let design = switch key.design {
        case .rounded?: "rounded"
        case .monospaced?: "monospaced"
        case .serif?: "serif"
        default: "default"
        }
        // The nearest of the widths measured, of the system font's own design.
        let width = key.width == 0 || design != "default" ? nil : faces.filter { $0.design == design }.map(\.width)
            .min { abs(($0 ?? 0) - key.width) < abs(($1 ?? 0) - key.width) } ?? nil
        let family = faces.filter { $0.design == design && $0.width == width }
        // Of an italic, only some weights are measured: the upright's stand for the others.
        let slanted = family.filter { $0.italic == key.italic }
        let candidates = (slanted.isEmpty ? family : slanted).sorted { $0.weight < $1.weight }
        guard let last = candidates.last else { return nil }
        let upper = candidates.first { $0.weight >= key.weight } ?? last
        let lower = candidates.last { $0.weight <= key.weight } ?? upper
        let t = upper.weight == lower.weight ? 0 : (key.weight - lower.weight) / (upper.weight - lower.weight)
        let a = lower.advances(at: key.size), b = t == 0 ? a : upper.advances(at: key.size)

        let em = key.size / 10000
        var advances: [UInt32: CGFloat] = [:]
        for (index, scalar) in characters.unicodeScalars.enumerated() where index < a.count {
            advances[scalar.value] = (a[index] + (b[index] - a[index]) * t) * em
        }
        if key.monospacedDigit, let digit = lower.digit {
            let points = [[17, digit[0]], [28, digit[1]]]
            let width = (Self.interpolate(points, key.size) + (key.size < 17 ? Self.interpolate(lower.tracking, key.size) : key.size > 28 ? Self.interpolate(lower.display, key.size) : 0)) * em
            for value in 0x30 ... 0x39 { advances[UInt32(value)] = width }
        }
        var kerns: [UInt64: CGFloat] = [:]
        if design == "default", width == nil {
            // Pairs are measured at two weights in a text size and at one in a large size.
            let isLarge = key.size >= 24
            let measured = self.kerns.filter { ($0.size >= 24) == isLarge }
            if let nearest = measured.min(by: { abs($0.weight - key.weight) < abs($1.weight - key.weight) }) {
                for (pair, value) in nearest.pairs {
                    let scalars = Array(pair.unicodeScalars)
                    if scalars.count == 2 { kerns[Sized.pair(scalars[0], scalars[1])] = value * em }
                }
            }
        }
        var stretch: CGFloat = 1
        if width != nil {
            var standard = key
            standard.width = 0
            // The letters', together: as much of each one's shape is its sides.
            let letters = (UInt32(0x41) ... 0x5A).map { $0 } + (UInt32(0x61) ... 0x7A)
            let own = letters.reduce(0) { $0 + (advances[$1] ?? 0) }
            let normal = make(standard).map { font in letters.reduce(0) { $0 + (font.advances[$1] ?? 0) } } ?? 0
            if own > 0, normal > 0 { stretch = own / normal }
        }
        return Sized(advances: advances, kerns: kerns, stretch: stretch)
    }

    /// The value at `x` of points `[x, value]` in order: between two, on the line between them.
    fileprivate static func interpolate(_ points: [[CGFloat]], _ x: CGFloat) -> CGFloat {
        guard let first = points.first, let last = points.last else { return 0 }
        if x <= first[0] { return first[1] }
        for (a, b) in zip(points, points.dropFirst()) where x <= b[0] {
            return a[1] + (b[1] - a[1]) * (x - a[0]) / (b[0] - a[0])
        }
        return last[1]
    }
}

extension SystemFontMetrics.Face {
    /// Each character's advance at `size`, in ten-thousandths of it. A character of no width keeps none.
    fileprivate func advances(at size: CGFloat) -> [CGFloat] {
        func more(_ row: [CGFloat], _ tracking: [[CGFloat]]) -> [CGFloat] {
            let t = SystemFontMetrics.interpolate(tracking, size)
            return t == 0 ? row : row.map { $0 == 0 ? 0 : $0 + t }
        }
        guard let first = sizes.first, let last = sizes.last else { return [] }
        if size <= first { return more(advances[0], tracking) }
        if size >= last { return more(advances[advances.count - 1], display) }
        let index = sizes.lastIndex { $0 <= size } ?? 0
        let t = (size - sizes[index]) / (sizes[index + 1] - sizes[index])
        return t == 0 ? advances[index] : zip(advances[index], advances[index + 1]).map { $0 + ($1 - $0) * t }
    }
}
#endif
