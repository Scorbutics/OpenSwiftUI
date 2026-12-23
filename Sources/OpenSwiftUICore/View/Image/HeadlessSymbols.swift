//
//  HeadlessSymbols.swift
//  OpenSwiftUICore
//
//  Status: Non-CoreUI only. On Apple platforms CoreUI's glyph catalog answers these questions.

#if !OPENSWIFTUI_LINK_COREUI
package import Foundation
@_spiOnly package import OpenRenderBoxShims
package import OpenCoreGraphicsShims

// MARK: - HeadlessSymbols

/// System symbols where CoreUI's catalog is not available: a table the host supplies in the file
/// named by `OPENSWIFTUI_SYMBOLS`. The symbols themselves are not open, so the table holds, for each
/// symbol, metrics measured on a system that has them (the box layout gives the image, where its
/// baseline falls and its cap height, at a point size, weight and image scale) and a stand-in drawing
/// from an icon set whose licence allows it. Layout around a symbol is then the system's; only the
/// drawing inside its box differs.
///
///     {
///       "symbols": {
///         "globe": {
///           "label": "Globe",
///           "viewBox": [0, 0, 24, 24],
///           "path": "M12 2 C6.48 2 2 6.48 2 12 … Z",
///           "evenOdd": false,
///           "sizes": [
///             { "pointSize": 17, "weight": 0, "scale": "large",
///               "width": 25.67, "height": 25.67, "baseline": 19, "capHeight": 11.44,
///               "drawn": [2, 2, 21.67, 21.67] }
///           ]
///         }
///       }
///     }
///
/// `path` is absolute SVG path data using only `M`, `L`, `Q`, `C` and `Z`, in `viewBox` coordinates;
/// it is drawn scaled to fill `drawn`, the rectangle the symbol's glyph covers in its box (the whole
/// box when it is left out). `baseline` is measured down from the box's top.
/// `weight` is a ``Font/Weight`` value (regular is 0, bold 0.4). A size not in the table is taken from
/// the entry of the same scale nearest in weight, then in point size, its metrics scaled by the ratio
/// of the point sizes, as symbols scale with the font they are set in.
package enum HeadlessSymbols {
    package struct Size: Decodable, Equatable {
        package var pointSize: CGFloat
        package var weight: CGFloat
        package var scale: String
        package var width: CGFloat
        package var height: CGFloat
        package var baseline: CGFloat
        package var capHeight: CGFloat
        package var drawn: [CGFloat]?
    }

    package struct Symbol: Decodable {
        package var label: String?
        package var viewBox: [CGFloat]
        package var path: String
        package var evenOdd: Bool?
        package var sizes: [Size]
    }

    /// The symbols by name. A file that writes each symbol on a line of its own, as a large table should, has
    /// only the symbols that are asked for decoded, when they are first; any other is decoded whole.
    package struct Table: ExpressibleByDictionaryLiteral {
        private struct Whole: Decodable {
            var symbols: [String: Symbol]
        }

        private final class Lines {
            let data: Data
            var ranges: [String: Range<Int>]
            var decoded: [String: Symbol] = [:]

            init(data: Data, ranges: [String: Range<Int>]) {
                self.data = data
                self.ranges = ranges
            }

            subscript(name: String) -> Symbol? {
                if let symbol = decoded[name] { return symbol }
                guard let range = ranges.removeValue(forKey: name) else { return nil }
                do {
                    let symbol = try JSONDecoder().decode(Symbol.self, from: Data(data[range]))
                    decoded[name] = symbol
                    return symbol
                } catch {
                    Log.externalWarning("The symbol table's \(name) is not a symbol: \(error)")
                    return nil
                }
            }
        }

        private var symbols: [String: Symbol]
        private var lines: Lines?

        package init(dictionaryLiteral elements: (String, Symbol)...) {
            symbols = Dictionary(elements) { _, last in last }
        }

        package init(json data: Data) throws {
            let data = Data(data)
            lines = Self.ranges(in: data).map { Lines(data: data, ranges: $0) }
            symbols = lines == nil ? try JSONDecoder().decode(Whole.self, from: data).symbols : [:]
        }

        package subscript(name: String) -> Symbol? {
            get { symbols[name] ?? lines?[name] }
            set {
                symbols[name] = newValue
                if newValue == nil { lines?.ranges[name] = nil; lines?.decoded[name] = nil }
            }
        }

        package var isEmpty: Bool {
            symbols.isEmpty && (lines.map { $0.ranges.isEmpty && $0.decoded.isEmpty } ?? true)
        }

        /// Where each symbol's value is, when every line between `"symbols": {` and its `}` is `"name": {…}`.
        private static func ranges(in data: Data) -> [String: Range<Int>]? {
            data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
                let space = UInt8(ascii: " "), quote = UInt8(ascii: "\""), open = UInt8(ascii: "{"), close = UInt8(ascii: "}")
                var ranges: [String: Range<Int>] = [:]
                var inside = false
                var start = 0
                while start < bytes.count {
                    let newline = bytes[start...].firstIndex(of: UInt8(ascii: "\n")) ?? bytes.count
                    defer { start = newline + 1 }
                    guard let first = bytes[start ..< newline].firstIndex(where: { $0 != space }) else { continue }
                    let line = bytes[first ..< newline]
                    guard inside else {
                        inside = line.elementsEqual("\"symbols\": {".utf8)
                        continue
                    }
                    if line.first == close { return ranges }
                    let end = line.last == UInt8(ascii: ",") ? newline - 1 : newline
                    guard line.first == quote,
                          let nameEnd = line.dropFirst().firstIndex(of: quote),
                          line[(nameEnd + 1)...].starts(with: ": {".utf8),
                          end > nameEnd + 4, bytes[end - 1] == close
                    else { return nil }
                    let value = nameEnd + 3
                    guard bytes[value] == open else { return nil }
                    ranges[String(decoding: line[(first + 1) ..< nameEnd], as: UTF8.self)] = value ..< end
                }
                return nil
            }
        }
    }

    /// The table, read from `OPENSWIFTUI_SYMBOLS` when first used; tests may set their own.
    nonisolated(unsafe) package static var table: Table = {
        guard let path = ProcessInfo.processInfo.environment["OPENSWIFTUI_SYMBOLS"],
              let data = FileManager.default.contents(atPath: path)
        else {
            return [:]
        }
        do {
            return try Table(json: data)
        } catch {
            Log.externalWarning("OPENSWIFTUI_SYMBOLS (\(path)) is not a symbol table: \(error)")
            return [:]
        }
    }()

    /// The accessibility label of a system symbol, as the table names it.
    package static func label(for name: String) -> String? {
        table[name]?.label
    }

    /// The symbol drawn for `name` in an environment that asks for a variant (`symbolVariant(_:)`, a tab
    /// bar's filled icons): the variant when the table has one, else the symbol itself.
    package static func variant(of name: String, environment: EnvironmentValues) -> String {
        let variants = environment.symbolVariants
        guard variants != .none else { return name }
        let shapes = [variants.shapeVariantName(name: name), name].compactMap { $0 }
        let filled = variants.contains(.fill) ? shapes.map { $0.hasSuffix(".fill") ? $0 : $0 + ".fill" } : []
        // The shape matters more than the fill: a circled symbol without a filled drawing stays circled.
        let candidates = shapes.indices.flatMap { index in (filled.isEmpty ? [] : [filled[index]]) + [shapes[index]] }
        return candidates.first { table[$0] != nil } ?? name
    }

    /// A symbol's box, laid out at `pointSize`, `weight` and `scale`: the table's nearest entry,
    /// scaled to the point size.
    package static func size(of symbol: Symbol, pointSize: CGFloat, weight: CGFloat, scale: Image.HashableScale) -> Size? {
        let scaleName: String
        switch scale {
        case .small, .ccSmall: scaleName = "small"
        case .medium, .ccMedium, .wtMedium: scaleName = "medium"
        case .large, .ccLarge: scaleName = "large"
        }
        let candidates = symbol.sizes.filter { $0.scale == scaleName }
        guard let nearest = candidates.min(by: { lhs, rhs in
            let l = (abs(lhs.weight - weight), abs(lhs.pointSize - pointSize))
            let r = (abs(rhs.weight - weight), abs(rhs.pointSize - pointSize))
            return l < r
        }) else {
            return nil
        }
        guard nearest.pointSize != pointSize, nearest.pointSize > 0 else {
            return nearest
        }
        let ratio = pointSize / nearest.pointSize
        var size = nearest
        size.pointSize = pointSize
        size.width *= ratio
        size.height *= ratio
        size.baseline *= ratio
        size.capHeight *= ratio
        size.drawn = size.drawn?.map { $0 * ratio }
        return size
    }

    /// The image a system symbol resolves to: a template whose contents draw the stand-in, laid out
    /// with the measured metrics. Nil when the table has no such symbol or no size for its scale.
    package static func resolve(
        name: String,
        location: Image.Location,
        label: AccessibilityImageLabel?,
        decorative: Bool,
        in context: ImageResolutionContext
    ) -> Image.Resolved? {
        guard let symbol = table[name] else { return nil }
        return resolve(symbol, name: name, location: location, label: label, decorative: decorative, in: context)
    }

    /// The image of a symbol, the system's or an app's own.
    package static func resolve(
        _ symbol: Symbol,
        name: String,
        location: Image.Location,
        label: AccessibilityImageLabel?,
        decorative: Bool,
        in context: ImageResolutionContext
    ) -> Image.Resolved? {
        let key = NamedImage.VectorKey(
            name: name,
            location: location,
            in: context.environment,
            textStyle: context.textStyle,
            idiom: 0
        )
        guard let size = size(of: symbol, pointSize: key.pointSize, weight: key.weight.value, scale: key.imageScale) else {
            return nil
        }
        let box = CGSize(width: size.width, height: size.height)
        let drawn = size.drawn.flatMap { $0.count == 4 ? CGRect(x: $0[0], y: $0[1], width: $0[2], height: $0[3]) : nil }
            ?? CGRect(origin: .zero, size: box)
        let contents = HeadlessSymbolContents(name: name, symbol: symbol, size: box, drawn: drawn)
        let scale = context.environment.displayScale
        var resolved = Image.Resolved(
            image: GraphicsImage(
                contents: .vectorLayer(VectorImageLayer(contents)),
                scale: scale,
                unrotatedPixelSize: box * scale,
                orientation: .up,
                isTemplate: true
            ),
            decorative: decorative,
            label: label
        )
        resolved.layoutMetrics = Image.LayoutMetrics(
            baselineOffset: size.height - size.baseline,
            capHeight: size.capHeight,
            contentSize: box,
            alignmentOrigin: .zero
        )
        return resolved
    }
}

// MARK: - HeadlessSymbolContents

/// A system symbol's stand-in drawing: the table's path, fitted to the symbol's box.
package final class HeadlessSymbolContents: VectorImageContents {
    package let name: String
    package let path: Path
    package let evenOdd: Bool
    /// Where the glyph is drawn in the symbol's box: the path's bounds.
    package let drawn: CGRect
    private let box: CGSize

    init(name: String, symbol: HeadlessSymbols.Symbol, size: CGSize, drawn: CGRect) {
        self.name = name
        self.box = size
        self.drawn = drawn
        self.evenOdd = symbol.evenOdd ?? false
        let viewBox = symbol.viewBox.count == 4
            ? CGRect(x: symbol.viewBox[0], y: symbol.viewBox[1], width: symbol.viewBox[2], height: symbol.viewBox[3])
            : CGRect(origin: .zero, size: size)
        self.path = Self.parse(symbol.path, from: viewBox, to: drawn)
        super.init()
    }

    override package var size: CGSize { box }

    override package var displayList: any ORBDisplayListContents {
        _openSwiftUIPlatformUnimplementedFailure()
    }

    override package func image(size: CGSize, imageScale: CGFloat, prefersMask: Bool) -> CGImage? {
        nil
    }

    /// Absolute `M`, `L`, `Q`, `C`, `Z` path data in `viewBox`, mapped onto `rect`.
    static func parse(_ data: String, from viewBox: CGRect, to rect: CGRect) -> Path {
        let sx = viewBox.width > 0 ? rect.width / viewBox.width : 1
        let sy = viewBox.height > 0 ? rect.height / viewBox.height : 1
        var tokens: [Substring] = []
        var current = ""
        func flush() {
            if !current.isEmpty { tokens.append(Substring(current)); current = "" }
        }
        for character in data {
            if "MLQCZ".contains(character) {
                flush()
                tokens.append(Substring(String(character)))
            } else if character == " " || character == "," || character == "\n" {
                flush()
            } else if character == "-", !current.isEmpty, !current.hasSuffix("e") {
                flush()
                current.append(character)
            } else {
                current.append(character)
            }
        }
        flush()
        var path = Path()
        var index = 0
        func point() -> CGPoint? {
            guard index + 1 < tokens.count,
                  let x = Double(tokens[index]), let y = Double(tokens[index + 1])
            else { return nil }
            index += 2
            return CGPoint(
                x: rect.minX + (CGFloat(x) - viewBox.minX) * sx,
                y: rect.minY + (CGFloat(y) - viewBox.minY) * sy
            )
        }
        var command: Character = "M"
        while index < tokens.count {
            if let first = tokens[index].first, "MLQCZ".contains(first) {
                command = first
                index += 1
                if command == "Z" {
                    path.closeSubpath()
                    continue
                }
            }
            switch command {
            case "M":
                guard let p = point() else { return path }
                path.move(to: p)
                command = "L"
            case "L":
                guard let p = point() else { return path }
                path.addLine(to: p)
            case "Q":
                guard let c = point(), let p = point() else { return path }
                path.addQuadCurve(to: p, control: c)
            case "C":
                guard let c1 = point(), let c2 = point(), let p = point() else { return path }
                path.addCurve(to: p, control1: c1, control2: c2)
            default:
                return path
            }
        }
        return path
    }
}
#endif
