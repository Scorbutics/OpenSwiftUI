//
//  HeadlessPathData.swift
//  OpenSwiftUICore
//
//  Status: OpenSwiftUI addition. A path as SVG path data, for a headless snapshot.

#if !OPENSWIFTUI_SWIFTUI_RENDERER
package import Foundation
package import OpenCoreGraphicsShims

/// A path's elements in its own coordinates, kept between frames: what moves (a scroll, a push) draws
/// the same paths elsewhere, and only their numbers are written again.
package struct HeadlessPathData {
    private var verbs: [UInt8] = []
    private var points: [CGPoint] = []

    /// `path` as SVG path data (`M L Q C Z`), its points taken through `transform`, each number to a
    /// thousandth.
    package static func svg(_ path: Path, transform: CGAffineTransform) -> String {
        Cache.shared.data(for: path).svg(transform: transform)
    }

    /// The bounds of a `path` of more than some hundreds of elements, worked out once; nil for any other.
    package static func longBounds(_ path: Path) -> CGRect? {
        guard case .path = path.storage else { return nil }
        return Cache.shared.data(for: path).longBounds
    }

    private var longBounds: CGRect?

    private init(_ path: Path) {
        if case let .rect(rect) = path.storage, !rect.isNull, !rect.isInfinite {
            verbs = [UInt8(ascii: "M"), UInt8(ascii: "L"), UInt8(ascii: "L"), UInt8(ascii: "L"), UInt8(ascii: "Z")]
            points = [
                CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY),
                CGPoint(x: rect.maxX, y: rect.maxY), CGPoint(x: rect.minX, y: rect.maxY),
            ]
            return
        }
        var verbs: [UInt8] = []
        var points: [CGPoint] = []
        path.forEach { element in
            switch element {
            case let .move(to: p):
                verbs.append(UInt8(ascii: "M"))
                points.append(p)
            case let .line(to: p):
                verbs.append(UInt8(ascii: "L"))
                points.append(p)
            case let .quadCurve(to: p, control: c):
                verbs.append(UInt8(ascii: "Q"))
                points.append(c)
                points.append(p)
            case let .curve(to: p, control1: c1, control2: c2):
                verbs.append(UInt8(ascii: "C"))
                points.append(c1)
                points.append(c2)
                points.append(p)
            case .closeSubpath:
                verbs.append(UInt8(ascii: "Z"))
            }
        }
        self.verbs = verbs
        longBounds = verbs.count > 512 ? path.boundingRect : nil
        self.points = points
    }

    private func svg(transform: CGAffineTransform) -> String {
        var out: [UInt8] = []
        out.reserveCapacity(verbs.count * 2 + points.count * 16)
        let space = UInt8(ascii: " ")
        var next = 0
        for verb in verbs {
            if !out.isEmpty { out.append(space) }
            out.append(verb)
            let count = switch verb {
            case UInt8(ascii: "Z"): 0
            case UInt8(ascii: "Q"): 2
            case UInt8(ascii: "C"): 3
            default: 1
            }
            for index in 0 ..< count {
                if index > 0 { out.append(space) }
                let p = points[next].applying(transform)
                next += 1
                Self.append(p.x, to: &out)
                out.append(space)
                Self.append(p.y, to: &out)
            }
        }
        return String(decoding: out, as: UTF8.self)
    }

    /// `value` rounded to a thousandth, in the fewest digits, as `String(Double)` writes it. In `Double`
    /// whatever `CGFloat` is: a 32-bit one (WebAssembly) holds no thousandth exactly.
    private static func append(_ value: CGFloat, to out: inout [UInt8]) {
        let scaled = (Double(value) * 1000).rounded()
        // Past 15 digits, and for what is no number: the slow way.
        guard abs(scaled) < 1e15 else {
            out.append(contentsOf: String(Double(value)).utf8)
            return
        }
        var thousandths = Int64(scaled)
        if thousandths < 0 {
            out.append(UInt8(ascii: "-"))
            thousandths = -thousandths
        }
        let (whole, fraction) = thousandths.quotientAndRemainder(dividingBy: 1000)
        let start = out.count
        var rest = whole
        repeat {
            out.append(UInt8(ascii: "0") + UInt8(truncatingIfNeeded: rest % 10))
            rest /= 10
        } while rest > 0
        out[start...].reverse()
        guard fraction > 0 else { return }
        out.append(UInt8(ascii: "."))
        var digits = fraction
        var unit: Int64 = 100
        while digits > 0 {
            out.append(UInt8(ascii: "0") + UInt8(truncatingIfNeeded: digits / unit))
            digits %= unit
            unit /= 10
        }
    }

    private final class Cache: @unchecked Sendable {
        static let shared = Cache()

        private enum Key: Hashable {
            case ellipse(x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat)
            case rounded(
                x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat,
                cornerWidth: CGFloat, cornerHeight: CGFloat, continuous: Bool
            )
            case box(ObjectIdentifier)
        }

        private let lock = NSLock()
        /// `box` keeps a path's storage alive, so its identity stays its own, and shared, so the path is
        /// copied before it is changed.
        private var entries: [Key: (data: HeadlessPathData, box: Path.PathBox?)] = [:]

        func data(for path: Path) -> HeadlessPathData {
            let key: Key
            var box: Path.PathBox?
            switch path.storage {
            case let .ellipse(rect):
                key = .ellipse(x: rect.origin.x, y: rect.origin.y, width: rect.size.width, height: rect.size.height)
            case let .roundedRect(rounded):
                key = .rounded(
                    x: rounded.rect.origin.x, y: rounded.rect.origin.y,
                    width: rounded.rect.size.width, height: rounded.rect.size.height,
                    cornerWidth: rounded.cornerSize.width, cornerHeight: rounded.cornerSize.height,
                    continuous: rounded.style == .continuous
                )
            case let .path(pathBox):
                key = .box(ObjectIdentifier(pathBox))
                box = pathBox
            default:
                return HeadlessPathData(path)
            }
            lock.lock()
            defer { lock.unlock() }
            if let entry = entries[key] { return entry.data }
            let data = HeadlessPathData(path)
            // A bound, not an eviction policy: a path that changes every frame is read once each.
            if entries.count >= 512 { entries.removeAll(keepingCapacity: true) }
            entries[key] = (data, box)
            return data
        }
    }
}
#endif
