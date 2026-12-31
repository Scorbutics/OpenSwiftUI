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
/// box when it is left out). A size may also be a row of those values in that order. `baseline` is measured down from the box's top.
/// `color` names the system colour a symbol that has colours of its own (`renderingMode(.original)`, multicolor) is
/// mostly drawn in; it is drawn whole in that one.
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
        /// The width, height and baseline before they were rounded to a pixel: what another point size is scaled from.
        package var exact: [CGFloat]?
        package init(
            pointSize: CGFloat, weight: CGFloat, scale: String,
            width: CGFloat, height: CGFloat, baseline: CGFloat, capHeight: CGFloat, drawn: [CGFloat]?
        ) {
            self.pointSize = pointSize
            self.weight = weight
            self.scale = scale
            self.width = width
            self.height = height
            self.baseline = baseline
            self.capHeight = capHeight
            self.drawn = drawn
        }

        private enum CodingKeys: CodingKey {
            case pointSize, weight, scale, width, height, baseline, capHeight, drawn, exact
        }

        /// By name, or as a row in the order of the names, `drawn`'s four numbers last.
        package init(from decoder: any Decoder) throws {
            if var row = try? decoder.unkeyedContainer() {
                func next() throws -> CGFloat { try row.decode(CGFloat.self) }
                pointSize = try next()
                weight = try next()
                scale = try row.decode(String.self)
                width = try next()
                height = try next()
                baseline = try next()
                capHeight = try next()
                drawn = [try next(), try next(), try next(), try next()]
                // A row's end may say how it was found instead.
                if let first = try? next() { exact = [first, try next(), try next()] }
                return
            }
            let values = try decoder.container(keyedBy: CodingKeys.self)
            pointSize = try values.decode(CGFloat.self, forKey: .pointSize)
            weight = try values.decode(CGFloat.self, forKey: .weight)
            scale = try values.decode(String.self, forKey: .scale)
            width = try values.decode(CGFloat.self, forKey: .width)
            height = try values.decode(CGFloat.self, forKey: .height)
            baseline = try values.decode(CGFloat.self, forKey: .baseline)
            capHeight = try values.decode(CGFloat.self, forKey: .capHeight)
            drawn = try values.decodeIfPresent([CGFloat].self, forKey: .drawn)
            exact = try values.decodeIfPresent([CGFloat].self, forKey: .exact)
        }
    }

    package struct Symbol: Decodable {
        package var label: String?
        package var viewBox: [CGFloat]
        package var path: String
        package var evenOdd: Bool?
        /// The system colour it is mostly drawn in where it shows its own colours, if it has any: `red`, `primary`…
        package var color: String? = nil
        package var sizes: [Size]
    }

    /// The symbols by name. A file that writes each symbol on a line of its own, as a large table should, has
    /// only the symbols that are asked for decoded, when they are first; any other is decoded whole.
    package struct Table: ExpressibleByDictionaryLiteral {
        private struct Whole: Decodable {
            var symbols: [String: Symbol]
            var undrawn: [String]?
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
        /// Names iOS has that the table has no drawing for.
        package private(set) var undrawn: Set<String> = []

        package init(dictionaryLiteral elements: (String, Symbol)...) {
            symbols = Dictionary(elements) { _, last in last }
        }

        package init(json data: Data) throws {
            let data = Data(data)
            lines = Self.ranges(in: data).map { Lines(data: data, ranges: $0) }
            symbols = [:]
            if lines == nil {
                let whole = try JSONDecoder().decode(Whole.self, from: data)
                symbols = whole.symbols
                undrawn = Set(whole.undrawn ?? [])
            } else {
                undrawn = Self.undrawn(in: data)
            }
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

        /// The names on the line `"undrawn": [...]`, before or after the symbols' own.
        private static func undrawn(in data: Data) -> Set<String> {
            let key = Data("\"undrawn\": ".utf8)
            guard let start = data.range(of: key)?.upperBound,
                  let end = data[start...].firstIndex(of: UInt8(ascii: "]")),
                  let names = try? JSONDecoder().decode([String].self, from: Data(data[start ... end]))
            else { return [] }
            return Set(names)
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

    nonisolated(unsafe) private static var undrawn: Set<String> = []

    /// Whether iOS has a symbol of this name, as far as the table says; without a table, any name is one.
    package static func exists(_ name: String) -> Bool { table.isEmpty || table[name] != nil || undrawn.contains(name) }

    /// The table, read from `OPENSWIFTUI_SYMBOLS` when first used; tests may set their own.
    nonisolated(unsafe) package static var table: Table = {
        guard let path = ProcessInfo.processInfo.environment["OPENSWIFTUI_SYMBOLS"],
              let data = FileManager.default.contents(atPath: path)
        else {
            return [:]
        }
        do {
            let read = try Table(json: data)
            undrawn = read.undrawn
            return read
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
        candidates(for: name, environment: environment).first { table[$0] != nil } ?? nearest(to: name) ?? name
    }

    /// For a symbol the table does not have: the one it is a variant of (`x.badge.plus`, `x.circle.fill`: `x`). A name
    /// that is no variant of one it has stays without a drawing, as iOS leaves a name it does not know.
    package static func nearest(to name: String) -> String? {
        var parts = name.split(separator: ".").map(String.init)
        if let badge = parts.lastIndex(of: "badge"), badge > 0 {
            let filled = parts.last == "fill" || parts[..<badge].contains("fill")
            parts = parts[..<badge].filter { $0 != "fill" }
            for known in [parts.joined(separator: ".") + ".fill", parts.joined(separator: ".")]
            where (filled || !known.hasSuffix(".fill")) && table[known] != nil {
                return known
            }
        }
        while parts.count > 1, ["fill", "circle", "square", "slash", "rectangle", "inverse"].contains(parts.last!) {
            parts.removeLast()
            let known = parts.joined(separator: ".")
            if table[known] != nil { return known }
        }
        return nil
    }

    /// The names a symbol in an environment that asks for a variant may go by, the one asked for first and its own
    /// last: `name.slash.circle.fill`, then with less of it. The slash matters most (an app's `network` is struck
    /// through in Harbour's recording, run 51474481705), then the shape: a circled symbol without a filled drawing
    /// stays circled.
    package static func candidates(for name: String, environment: EnvironmentValues) -> [String] {
        let variants = environment.symbolVariants
        guard variants != .none else { return [name] }
        let isFilled = name.hasSuffix(".fill")
        let base = isFilled ? String(name.dropLast(5)) : name
        let slashed = variants.contains(.slash) && !base.hasSuffix(".slash") ? [base + ".slash", base] : [base]
        let shaped = slashed.flatMap { name in [variants.shapeVariantName(name: name), name].compactMap { $0 } }
        return shaped.flatMap { isFilled || variants.contains(.fill) ? [$0 + ".fill", $0] : [$0] } + [name]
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
        if let exact = nearest.exact, exact.count == 3 {
            // Each on the phone's pixels (motu's SymbolSizes probe, run 52700220153: a square of 24 points is 27⅔ × 25, not
            // what 17's 19⅓ × 17⅓ would be scaled). The baseline and the drawing are 17's scaled, the drawing in the middle:
            // a share symbol beside a text of 40 points stands on the line 17's 18 gives, not the probe's 18.23.
            func pixels(_ value: CGFloat) -> CGFloat { (value * 3).rounded() / 3 }
            let scaled = size.width
            // The room above and below the drawing is on the pixels itself, which makes the box taller or shorter (motu's
            // Tenths, ios-apps run 53030289505: at 22 points circle, share, minus and trash ⅓ to ½ taller than scaled).
            let around = around(pointSize: pointSize, scale: nearest.scale), more = pixels(around) - around
            size.width = pixels(exact[0] * ratio)
            size.height = pixels(exact[1] * ratio + 2 * more)
            size.baseline = pixels(size.baseline + more)
            size.drawn?[0] += (size.width - scaled) / 2
        }
        return size
    }

    /// The room above and below a symbol's drawing in its box, before it is on the pixels.
    private static func around(pointSize: CGFloat, scale: String) -> CGFloat {
        pointSize * 0.0684 * (scale == "small" ? 0.7 : scale == "large" ? 1.37 : 1)
    }

    /// How far a stack counts a symbol from its baseline: the room around the drawing is not (motu's Tenths, ios-apps run
    /// 53030289505: a bar 2⅓, 3⅓ and 5 over a circle of 17, 22 and 34 points, and one point more under it).
    private static func spacingOffset(of size: Size) -> CGFloat {
        let around = around(pointSize: size.pointSize, scale: size.scale)
        func pixels(_ value: CGFloat) -> CGFloat { (value * 3).rounded() / 3 }
        guard let exact = size.exact, exact.count == 3 else { return size.height - size.baseline - pixels(around) }
        return pixels((exact[1] - exact[2]) * size.pointSize / 17 - around)
    }

    private static func ownColor(_ name: String) -> Color? {
        switch name {
        case "red": .red
        case "orange": .orange
        case "yellow": .yellow
        case "green": .green
        case "mint": .mint
        case "teal": .teal
        case "cyan": .cyan
        case "blue": .blue
        case "indigo": .indigo
        case "purple": .purple
        case "pink": .pink
        case "brown": .brown
        case "gray": .gray
        case "primary": .primary
        case "secondary": .secondary
        default: nil
        }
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
        // A placeholder has the room of a filled circle, and is a box around it (redactable-ios, motu's ios-apps run
        // 52749864338: 17 by 17 in the 19⅔ of the symbol).
        let isRedacted = context.environment.shouldRedactSymbolImages
        let symbol = isRedacted ? table["circle.fill"] ?? symbol : symbol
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
        let contents = HeadlessSymbolContents(name: name, symbol: symbol, size: box, drawn: drawn, path: isRedacted ? Path(drawn) : nil)
        if isRedacted { contents.color = Color.foreground.resolve(in: context.environment).multiplyingOpacity(by: RedactionGlyph.opacity) }
        switch isRedacted ? nil : context.effectiveSymbolRenderingMode?.storage {
        case .palette: contents.split(isPalette: true)
        case .hierarchical: contents.split(isPalette: false)
        default: break
        }
        if let mode = context.symbolRenderingMode ?? context.environment.symbolRenderingMode, mode.storage == .multicolor, !isRedacted {
            contents.color = symbol.color.flatMap(ownColor)?.resolve(in: context.environment)
            if symbol.color == nil { contents.whitenEnclosed() }
        }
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
            alignmentOrigin: .zero,
            spacingOffset: spacingOffset(of: size)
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
    /// The colour of its own it is drawn in, whatever the foreground style.
    package fileprivate(set) var color: Color.Resolved?
    /// Its parts from the back to the front and the level of the style each takes; none: it is drawn whole, in one.
    package private(set) var parts: [(level: Int, contents: HeadlessSymbolContents)] = []
    /// What the styles of its parts are resolved as.
    package private(set) var styleResolverMode = ShapeStyle.ResolverMode(foregroundLevels: 1)
    private let box: CGSize

    /// A part of `whole`.
    private init(_ whole: HeadlessSymbolContents, path: Path) {
        name = whole.name
        box = whole.box
        drawn = whole.drawn
        evenOdd = whole.evenOdd
        self.path = path
        super.init()
    }

    fileprivate func split(isPalette: Bool) {
        guard let parts = HeadlessSymbolParts.parts(of: name, path: path, in: drawn) else { return }
        self.parts = parts.map { ($0.level, HeadlessSymbolContents(self, path: $0.path)) }
        styleResolverMode = .init(foregroundLevels: 3, options: isPalette ? .foregroundPalette : [])
    }

    /// In colours of its own, a symbol in a filled shape is white on it, and the shape takes the foreground style
    /// (CruiseControl's pencil.circle.fill in blue, motu's ios-apps run 52720735771).
    fileprivate func whitenEnclosed() {
        guard name.hasSuffix(".fill"), let parts = HeadlessSymbolParts.parts(of: name, path: path, in: drawn),
              parts.count == 2, parts[0].level == 2 else { return }
        self.parts = parts.enumerated().map { ($0.offset, HeadlessSymbolContents(self, path: $0.element.path)) }
        self.parts[1].contents.color = Color.white.resolve(in: EnvironmentValues())
    }

    init(name: String, symbol: HeadlessSymbols.Symbol, size: CGSize, drawn: CGRect, path: Path? = nil) {
        self.name = name
        self.box = size
        self.drawn = drawn
        self.evenOdd = symbol.evenOdd ?? false
        let viewBox = symbol.viewBox.count == 4
            ? CGRect(x: symbol.viewBox[0], y: symbol.viewBox[1], width: symbol.viewBox[2], height: symbol.viewBox[3])
            : CGRect(origin: .zero, size: size)
        self.path = path ?? Self.parse(symbol.path, from: viewBox, to: drawn)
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

/// The names of the system's symbols, for what makes images of them outside SwiftUI.
@_spi(Headless)
public enum _HeadlessSymbolNames {
    public static func exists(_ name: String) -> Bool { HeadlessSymbols.exists(name) }
}
#endif
