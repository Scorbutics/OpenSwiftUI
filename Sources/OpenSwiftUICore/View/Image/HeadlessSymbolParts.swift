//
//  HeadlessSymbolParts.swift
//  OpenSwiftUICore
//
//  Status: OpenSwiftUI addition for platforms without CoreUI's glyphs. Which part of a symbol's stand-in drawing takes the
//  primary style and which another, where several are given or the symbol is hierarchical: told from the symbol's name
//  and where the drawing's outlines are. Measured on iOS with motu's Paints (ios-apps run 52186709496).

#if !OPENSWIFTUI_LINK_COREUI
import Foundation
import OpenCoreGraphicsShims

enum HeadlessSymbolParts {
    /// A part of a drawing and the level of the style it takes: 0 the primary's.
    struct Part {
        var level: Int
        var path: Path
    }

    private struct Outline {
        var elements: [Path.Element]
        var bounds: CGRect
        var area: CGFloat { bounds.width * bounds.height }
    }

    private static let enclosures: Set<String> = [
        "circle", "square", "rectangle", "triangle", "shield", "octagon", "seal", "hexagon", "diamond", "app", "capsule",
    ]

    /// The parts of the symbol `name`, drawn as `path` in `box`, from the back to the front; nil: it is in one part.
    static func parts(of name: String, path: Path, in box: CGRect) -> [Part]? {
        let words = name.split(separator: ".").map(String.init)
        let outlines = outlines(of: path)
        guard outlines.count > 1, let largest = outlines.indices.max(by: { outlines[$0].area < outlines[$1].area }) else { return nil }
        // The front ones take the primary style; the others, which are behind them, that of `level`.
        func split(_ level: Int, whole: Bool = false, isFront: (Int) -> Bool) -> [Part]? {
            let front = outlines.indices.filter(isFront), back = outlines.indices.filter { !isFront($0) }
            guard !front.isEmpty, !back.isEmpty else { return nil }
            return [Part(level: level, path: joined(back.map { outlines[$0] })), Part(level: 0, path: joined(front.map { outlines[$0] }))]
        }
        if words.contains("badge") {
            guard let badge = outlines.indices.filter({ isBadge(outlines[$0].bounds, in: box) }).max(by: { outlines[$0].area < outlines[$1].area }) else { return nil }
            return split(1) { outlines[badge].bounds.insetBy(dx: -0.01, dy: -0.01).contains(outlines[$0].bounds) }
        }
        if words.starts(with: ["square", "and"]), words.count > 2, words[2] == "arrow" {
            return split(1) { $0 != largest }
        }
        if words.starts(with: ["speaker", "wave"]), let speaker = outlines.indices.min(by: { outlines[$0].bounds.minX < outlines[$1].bounds.minX }) {
            return split(1) { outlines[speaker].bounds.contains(outlines[$0].bounds) }
        }
        if words.last == "fill", words.count > 2, enclosures.contains(words[words.count - 2]) {
            // The enclosure is whole under what was cut out of it.
            return split(2) { $0 != largest }
        }
        if words.count > 1, let last = words.last, enclosures.contains(last) {
            // The enclosure's line has an outer edge and an inner one.
            let width = outlines[largest].bounds.width
            guard let inner = outlines.indices.filter({ $0 != largest && outlines[$0].bounds.width > 0.7 * width })
                .max(by: { outlines[$0].area < outlines[$1].area }) else { return nil }
            return split(1) { $0 != largest && $0 != inner }
        }
        return nil
    }

    /// About as wide as it is high (a stand-in is stretched to its symbol), small, and off the middle.
    private static func isBadge(_ bounds: CGRect, in box: CGRect) -> Bool {
        guard bounds.height > 0, box.width > 0 else { return false }
        let share = bounds.width / box.width
        return (0.7 ... 1.45).contains(bounds.width / bounds.height) && (0.22 ... 0.62).contains(share)
            && abs(bounds.midX - box.midX) > 0.15 * box.width
    }

    private static func outlines(of path: Path) -> [Outline] {
        var all: [[Path.Element]] = []
        path.forEach { element in
            if case .move = element { all.append([]) }
            if all.isEmpty { all.append([]) }
            all[all.count - 1].append(element)
        }
        return all.filter { $0.count > 1 }.map { Outline(elements: $0, bounds: joined([$0]).boundingRect) }
    }

    private static func joined(_ outlines: [Outline]) -> Path { joined(outlines.map(\.elements)) }

    private static func joined(_ outlines: [[Path.Element]]) -> Path {
        var path = Path()
        for element in outlines.joined() {
            switch element {
            case let .move(to): path.move(to: to)
            case let .line(to): path.addLine(to: to)
            case let .quadCurve(to, control): path.addQuadCurve(to: to, control: control)
            case let .curve(to, control1, control2): path.addCurve(to: to, control1: control1, control2: control2)
            case .closeSubpath: path.closeSubpath()
            }
        }
        return path
    }
}
#endif
