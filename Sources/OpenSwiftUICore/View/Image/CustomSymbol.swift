//
//  CustomSymbol.swift
//  OpenSwiftUICore
//
//  Status: Non-CoreUI only. An app's own symbols (`<name>.symbolset`), from the SVG template Apple documents
//  ("Creating custom symbol images for your app"): the drawings of each weight and scale are groups named
//  `Regular-M`, at a hundred points, on the baseline, between two margins. WIP: the regular weight's drawing,
//  in one colour (its layers' annotations are not read).

#if !OPENSWIFTUI_LINK_COREUI
import Foundation
import OpenCoreGraphicsShims

enum CustomSymbols {
    private static let cache = AtomicBox<[String: HeadlessSymbols.Symbol?]>(wrappedValue: [:])

    static func symbol(named name: String, bundle: Bundle) -> HeadlessSymbols.Symbol? {
        let key = "\(bundle.bundlePath)|\(name)"
        if let cached = cache.wrappedValue[key] { return cached }
        let result = AssetCatalogs.setDirectory(named: name, kind: "symbolset", bundle: bundle) { directory in
            (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil))?
                .first { $0.pathExtension.lowercased() == "svg" }
                .flatMap { try? String(contentsOf: $0, encoding: .utf8) }
                .flatMap(symbol(template:))
        }
        cache.access { $0[key] = result }
        return result
    }

    /// Each scale's size beside the medium one's, as the system's symbols have them.
    private static let ratios = [("medium", "M", 1), ("small", "S", 0.796), ("large", "L", 1.165)] as [(String, String, CGFloat)]

    static func symbol(template svg: String) -> HeadlessSymbols.Symbol? {
        // The template's cap height, in the type size its drawings are at.
        let points: CGFloat = 100, capHeight: CGFloat = 70.459
        guard let (letter, ratio) = ratios.lazy.map({ ($0.1, $0.2) }).first(where: { group("Regular-\($0.0)", in: svg) != nil }),
              let drawing = group("Regular-\(letter)", in: svg)
        else { return nil }
        let data = drawing.components(separatedBy: " d=\"").dropFirst().map { String($0.prefix { $0 != "\"" }) }.joined(separator: " ")
        let unit = CGRect(x: 0, y: 0, width: 1, height: 1)
        let ink = HeadlessSymbolContents.parse(data, from: unit, to: unit).boundingRect
        guard !ink.isEmpty, !ink.isNull else { return nil }
        // Where the template has the drawing. Apple's own places it by a move, from the margin and the baseline; one
        // saved again by a drawing program has every point on the page's scale.
        let left = guide("left-margin-Regular-\(letter)", in: svg) ?? guide("left-margin", in: svg)
        let right = guide("right-margin-Regular-\(letter)", in: svg) ?? guide("right-margin", in: svg)
        var place = ink
        if let baseline = guide("Baseline-\(letter)", in: svg) {
            place = ink.applying(transform(of: "Regular-\(letter)", in: svg)).offsetBy(dx: 0, dy: -baseline.y)
            place.origin.x = left.map { $0.x <= place.minX ? place.minX - $0.x : 0 } ?? 0
        }
        let width = max(left.flatMap { left in right.map { $0.x - left.x } } ?? 0, place.maxX)
        let sizes = ratios.map { scale, _, other in
            let k = other / ratio
            return HeadlessSymbols.Size(
                pointSize: points, weight: 0, scale: scale,
                width: width * k, height: place.height * k, baseline: -place.minY * k, capHeight: capHeight,
                drawn: [place.minX * k, 0, place.width * k, place.height * k]
            )
        }
        return HeadlessSymbols.Symbol(
            label: nil, viewBox: [ink.minX, ink.minY, ink.width, ink.height], path: data, evenOdd: false, sizes: sizes
        )
    }

    /// What is inside the group with this id.
    private static func group(_ id: String, in svg: String) -> Substring? {
        guard let start = svg.range(of: "id=\"\(id)\""),
              let end = svg.range(of: "</g>", range: start.upperBound ..< svg.endIndex)
        else { return nil }
        let inside = svg[start.upperBound ..< end.lowerBound]
        return inside.contains(" d=\"") ? inside : nil
    }

    /// The tag with this id, up to its end.
    private static func tag(_ id: String, in svg: String) -> Substring? {
        guard let found = svg.range(of: "id=\"\(id)\""),
              let start = svg.range(of: "<", options: .backwards, range: svg.startIndex ..< found.lowerBound),
              let end = svg.range(of: ">", range: found.upperBound ..< svg.endIndex)
        else { return nil }
        return svg[start.lowerBound ..< end.lowerBound]
    }

    private static func attribute(_ name: String, of tag: Substring) -> Substring? {
        tag.range(of: "\\s\(name)=\"", options: .regularExpression).map { tag[$0.upperBound...].prefix { $0 != "\"" } }
    }

    private static func numbers(_ text: Substring) -> [CGFloat] {
        text.split { !($0.isNumber || $0 == "." || $0 == "-") }.compactMap { Double($0).map { CGFloat($0) } }
    }

    /// Where the guide with this id starts: a line, or the path a drawing program made of it.
    private static func guide(_ id: String, in svg: String) -> CGPoint? {
        guard let tag = tag(id, in: svg) else { return nil }
        if let x = attribute("x1", of: tag).flatMap({ Double($0) }), let y = attribute("y1", of: tag).flatMap({ Double($0) }) {
            return CGPoint(x: x, y: y)
        }
        guard let path = attribute("d", of: tag).map(numbers), path.count >= 2 else { return nil }
        return CGPoint(x: path[0], y: path[1])
    }

    private static func transform(of id: String, in svg: String) -> CGAffineTransform {
        guard let text = tag(id, in: svg).flatMap({ attribute("transform", of: $0) }), text.hasPrefix("matrix") else { return .identity }
        let m = numbers(text)
        return m.count == 6 ? CGAffineTransform(a: m[0], b: m[1], c: m[2], d: m[3], tx: m[4], ty: m[5]) : .identity
    }
}
#endif
