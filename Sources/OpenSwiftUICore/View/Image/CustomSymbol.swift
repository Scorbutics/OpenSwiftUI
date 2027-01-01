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
        let data = drawing.components(separatedBy: " d=\"").dropFirst().map { absolute($0.prefix { $0 != "\"" }) }.joined(separator: " ")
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

    /// SVG path data as the absolute `M`, `L`, `Q`, `C` and `Z` a symbol is drawn from: relative, one-coordinate and
    /// shorthand commands written out, arcs as the curves beside them.
    static func absolute(_ data: some StringProtocol) -> String {
        let bytes = Array(data.utf8)
        var at = 0
        func skip() { while at < bytes.count, bytes[at] == 0x20 || bytes[at] == 0x2C || (0x09 ... 0x0D).contains(bytes[at]) { at += 1 } }
        func isDigit(_ i: Int) -> Bool { i < bytes.count && (0x30 ... 0x39).contains(bytes[i]) }
        func number() -> CGFloat? {
            skip()
            let start = at
            if at < bytes.count, bytes[at] == 0x2D || bytes[at] == 0x2B { at += 1 }
            while isDigit(at) { at += 1 }
            if at < bytes.count, bytes[at] == 0x2E { at += 1; while isDigit(at) { at += 1 } }
            if at < bytes.count, bytes[at] == 0x65 || bytes[at] == 0x45 {
                let sign = at + 1 < bytes.count && (bytes[at + 1] == 0x2D || bytes[at + 1] == 0x2B) ? 1 : 0
                if isDigit(at + 1 + sign) { at += 1 + sign; while isDigit(at) { at += 1 } }
            }
            guard let value = Double(String(decoding: bytes[start ..< at], as: UTF8.self)) else { at = start; return nil }
            return CGFloat(value)
        }
        /// An arc's flag: one digit, which the next number may follow at once.
        func flag() -> Bool? {
            skip()
            guard at < bytes.count, bytes[at] == 0x30 || bytes[at] == 0x31 else { return nil }
            defer { at += 1 }
            return bytes[at] == 0x31
        }
        var out: [String] = []
        var pen = CGPoint.zero, start = CGPoint.zero, control: (kind: Character, point: CGPoint)?
        func write(_ command: String, _ points: CGPoint...) {
            out.append(command + points.map { "\(Double($0.x)) \(Double($0.y))" }.joined(separator: " "))
        }
        var command: Character = " "
        while true {
            skip()
            guard at < bytes.count else { break }
            let next = Character(Unicode.Scalar(bytes[at]))
            if next.isLetter { command = next; at += 1 } else if command == " " || command == "Z" || command == "z" { break }
            let isRelative = command.isLowercase
            func point() -> CGPoint? {
                guard let x = number(), let y = number() else { return nil }
                return isRelative ? CGPoint(x: pen.x + x, y: pen.y + y) : CGPoint(x: x, y: y)
            }
            let previous = control
            control = nil
            func mirrored(_ kind: Character) -> CGPoint {
                guard let previous, previous.kind == kind else { return pen }
                return CGPoint(x: 2 * pen.x - previous.point.x, y: 2 * pen.y - previous.point.y)
            }
            switch command.uppercased() {
            case "M":
                guard let p = point() else { return out.joined(separator: " ") }
                write("M", p); pen = p; start = p
                command = isRelative ? "l" : "L"
            case "L":
                guard let p = point() else { return out.joined(separator: " ") }
                write("L", p); pen = p
            case "H":
                guard let x = number() else { return out.joined(separator: " ") }
                pen.x = isRelative ? pen.x + x : x; write("L", pen)
            case "V":
                guard let y = number() else { return out.joined(separator: " ") }
                pen.y = isRelative ? pen.y + y : y; write("L", pen)
            case "C":
                guard let a = point(), let b = point(), let p = point() else { return out.joined(separator: " ") }
                write("C", a, b, p); control = ("C", b); pen = p
            case "S":
                let a = mirrored("C")
                guard let b = point(), let p = point() else { return out.joined(separator: " ") }
                write("C", a, b, p); control = ("C", b); pen = p
            case "Q":
                guard let a = point(), let p = point() else { return out.joined(separator: " ") }
                write("Q", a, p); control = ("Q", a); pen = p
            case "T":
                let a = mirrored("Q")
                guard let p = point() else { return out.joined(separator: " ") }
                write("Q", a, p); control = ("Q", a); pen = p
            case "A":
                guard let rx = number(), let ry = number(), let turn = number(), let isLarge = flag(), let isSweep = flag(), let p = point()
                else { return out.joined(separator: " ") }
                for (a, b, end) in curves(from: pen, to: p, rx: abs(rx), ry: abs(ry), turn: turn * .pi / 180, isLarge: isLarge, isSweep: isSweep) {
                    write("C", a, b, end)
                }
                pen = p
            case "Z":
                out.append("Z"); pen = start
            default:
                return out.joined(separator: " ")
            }
        }
        return out.joined(separator: " ")
    }

    /// An elliptical arc as curves of a quarter turn at most (SVG 1.1, appendix F.6).
    private static func curves(from: CGPoint, to: CGPoint, rx: CGFloat, ry: CGFloat, turn: CGFloat, isLarge: Bool, isSweep: Bool) -> [(CGPoint, CGPoint, CGPoint)] {
        guard from != to else { return [] }
        guard rx > 0, ry > 0 else { return [(from, to, to)] }
        let c = cos(turn), s = sin(turn)
        let dx = (from.x - to.x) / 2, dy = (from.y - to.y) / 2
        let x = c * dx + s * dy, y = c * dy - s * dx
        let grown = max(1, (x * x / (rx * rx) + y * y / (ry * ry)).squareRoot())
        let rx = rx * grown, ry = ry * grown
        let over = rx * rx * y * y + ry * ry * x * x
        let k = max(0, (rx * rx * ry * ry - over) / over).squareRoot() * (isLarge == isSweep ? -1 : 1)
        let cx = k * rx * y / ry, cy = -k * ry * x / rx
        let center = CGPoint(x: c * cx - s * cy + (from.x + to.x) / 2, y: s * cx + c * cy + (from.y + to.y) / 2)
        let first = atan2((y - cy) / ry, (x - cx) / rx)
        var sweep = atan2((-y - cy) / ry, (-x - cx) / rx) - first
        if isSweep, sweep < 0 { sweep += 2 * .pi }
        if !isSweep, sweep > 0 { sweep -= 2 * .pi }
        let count = max(1, Int((abs(sweep) / (.pi / 2) - 0.0001).rounded(.up))), step = sweep / CGFloat(count)
        let reach = 4 / 3 * tan(step / 4)
        func place(_ u: CGFloat, _ v: CGFloat) -> CGPoint { CGPoint(x: center.x + c * rx * u - s * ry * v, y: center.y + s * rx * u + c * ry * v) }
        return (0 ..< count).map { i in
            let a = first + CGFloat(i) * step, b = a + step
            return (
                place(cos(a) - reach * sin(a), sin(a) + reach * cos(a)), place(cos(b) + reach * sin(b), sin(b) - reach * cos(b)),
                i == count - 1 ? to : place(cos(b), sin(b))
            )
        }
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
