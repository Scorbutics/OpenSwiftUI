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
        let left = position("left-margin-Regular-\(letter)", in: svg), right = position("right-margin-Regular-\(letter)", in: svg)
        // A drawing's own zero is its left margin.
        let width = left.flatMap { left in right.map { $0 - left } } ?? ink.maxX
        let sizes = ratios.map { scale, _, other in
            let k = other / ratio
            return HeadlessSymbols.Size(
                pointSize: points, weight: 0, scale: scale,
                width: width * k, height: ink.height * k, baseline: -ink.minY * k, capHeight: capHeight,
                drawn: [ink.minX * k, 0, ink.width * k, ink.height * k]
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

    /// Where the vertical guide with this id is.
    private static func position(_ id: String, in svg: String) -> CGFloat? {
        guard let start = svg.range(of: "id=\"\(id)\""),
              let x = svg.range(of: " x1=\"", range: start.upperBound ..< svg.endIndex)
        else { return nil }
        return Double(svg[x.upperBound...].prefix { $0 != "\"" }).map { CGFloat($0) }
    }
}
#endif
