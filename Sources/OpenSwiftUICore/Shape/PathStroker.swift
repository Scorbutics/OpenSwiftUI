//
//  PathStroker.swift
//  OpenSwiftUICore
//
//  Status: Complete (off CoreGraphics only)

#if !canImport(CoreGraphics)
public import Foundation

// MARK: - PathStroker

/// The outline of a stroked path, computed where CoreGraphics is not there to
/// compute it.
///
/// OpenRenderBox records a stroke lazily and converts it with CoreGraphics the
/// first time the path is read. Off Apple platforms that conversion does not
/// exist, so ``Path/strokedPath(_:)`` builds the outline here instead.
///
/// The outline is a union of simple pieces: a quadrilateral for every flattened
/// segment, a join for every corner, a cap for every open end. Every piece is
/// wound the same way, so filling the result with the nonzero rule (as a
/// stroked shape is filled) paints exactly the stroked area. A segment's piece
/// is the one CoreGraphics prints for it, point for point; joins and caps are not.
package struct PathStroker {
    package var style: StrokeStyle

    /// The largest distance, in the path's units, between a curve and the
    /// polyline that stands for it.
    package var tolerance: CGFloat = 0.02

    package init(style: StrokeStyle) {
        self.style = style
    }

    package func stroke(_ path: Path) -> Path {
        let halfWidth = style.lineWidth / 2
        guard halfWidth > 0, halfWidth.isFinite else { return Path() }
        var outline = Path()
        for polyline in dashed(Self.polylines(of: path, tolerance: tolerance)) {
            for piece in pieces(of: polyline, halfWidth: halfWidth) {
                Self.addPolygon(piece, to: &outline)
            }
        }
        return outline
    }

    // MARK: Flattening

    /// One subpath as points, its curves flattened.
    package struct Polyline: Equatable {
        package var points: [CGPoint]
        package var closed: Bool
    }

    package static func polylines(of path: Path, tolerance: CGFloat) -> [Polyline] {
        var result: [Polyline] = []
        var current = Polyline(points: [], closed: false)
        var last = CGPoint.zero
        func finish() {
            if !current.points.isEmpty { result.append(current) }
            current = Polyline(points: [], closed: false)
        }
        path.forEach { element in
            switch element {
            case let .move(to: p):
                finish()
                current.points = [p]
                last = p
            case let .line(to: p):
                if current.points.isEmpty { current.points = [last] }
                current.points.append(p)
                last = p
            case let .quadCurve(to: p, control: c):
                if current.points.isEmpty { current.points = [last] }
                let p0 = last
                let n = segmentCount(bend: distance(CGPoint(x: p0.x - 2 * c.x + p.x, y: p0.y - 2 * c.y + p.y), .zero) / 4, tolerance: tolerance)
                for i in 1 ... n {
                    let t = CGFloat(i) / CGFloat(n), u = 1 - t
                    current.points.append(CGPoint(
                        x: u * u * p0.x + 2 * u * t * c.x + t * t * p.x,
                        y: u * u * p0.y + 2 * u * t * c.y + t * t * p.y
                    ))
                }
                last = p
            case let .curve(to: p, control1: c1, control2: c2):
                if current.points.isEmpty { current.points = [last] }
                let p0 = last
                let n = segmentCount(bend: 0.75 * max(
                    distance(CGPoint(x: p0.x - 2 * c1.x + c2.x, y: p0.y - 2 * c1.y + c2.y), .zero),
                    distance(CGPoint(x: c1.x - 2 * c2.x + p.x, y: c1.y - 2 * c2.y + p.y), .zero)
                ), tolerance: tolerance)
                for i in 1 ... n {
                    let t = CGFloat(i) / CGFloat(n), u = 1 - t
                    let a = u * u * u, b = 3 * u * u * t, c = 3 * u * t * t, d = t * t * t
                    current.points.append(CGPoint(
                        x: a * p0.x + b * c1.x + c * c2.x + d * p.x,
                        y: a * p0.y + b * c1.y + c * c2.y + d * p.y
                    ))
                }
                last = p
            case .closeSubpath:
                if let first = current.points.first {
                    current.closed = true
                    result.append(current)
                    current = Polyline(points: [first], closed: false)
                    last = first
                    // A close leaves the pen at the start: a following line
                    // begins there, a following move replaces it.
                    current.points = []
                }
            }
        }
        finish()
        return result.compactMap { polyline in
            var points: [CGPoint] = []
            for p in polyline.points where points.last.map({ distance($0, p) > 1e-9 }) ?? true {
                points.append(p)
            }
            if polyline.closed, points.count > 1, let first = points.first, distance(first, points[points.count - 1]) <= 1e-9 {
                points.removeLast()
            }
            guard !points.isEmpty else { return nil }
            return Polyline(points: points, closed: polyline.closed && points.count > 2)
        }
    }

    /// How many chords keep a curve within `tolerance` of them. `bend` bounds how far
    /// the curve strays from one chord across it: a quarter of a quadratic's second
    /// difference, three quarters of a cubic's largest; n chords stray 1/n² of it.
    private static func segmentCount(bend: CGFloat, tolerance: CGFloat) -> Int {
        guard bend.isFinite, bend > 0 else { return 1 }
        return min(max(Int((bend / tolerance).squareRoot().rounded(.up)), 1), 256)
    }

    // MARK: Dashes

    private func dashed(_ polylines: [Polyline]) -> [Polyline] {
        let pattern = style.dash.map { max($0, 0) }
        let period = pattern.reduce(0, +)
        guard !pattern.isEmpty, period > 0, period.isFinite else { return polylines }
        var result: [Polyline] = []
        for polyline in polylines {
            var points = polyline.points
            if polyline.closed, let first = points.first { points.append(first) }
            guard points.count > 1 else { continue }
            // Where in the pattern the subpath starts.
            var phase = style.dashPhase.truncatingRemainder(dividingBy: period)
            if phase < 0 { phase += period }
            var index = 0
            while phase >= pattern[index] {
                phase -= pattern[index]
                index = (index + 1) % pattern.count
            }
            var remaining = pattern[index] - phase
            var on = index % 2 == 0
            var dash: [CGPoint] = on ? [points[0]] : []
            for i in 1 ..< points.count {
                var a = points[i - 1]
                let b = points[i]
                var length = Self.distance(a, b)
                while length > remaining {
                    let t = remaining / length
                    let split = CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
                    if on {
                        dash.append(split)
                        result.append(Polyline(points: dash, closed: false))
                        dash = []
                    } else {
                        dash = [split]
                    }
                    on.toggle()
                    length -= remaining
                    a = split
                    index = (index + 1) % pattern.count
                    remaining = pattern[index]
                }
                remaining -= length
                if on { dash.append(b) }
            }
            if on, !dash.isEmpty { result.append(Polyline(points: dash, closed: false)) }
        }
        return result
    }

    // MARK: Pieces

    private func pieces(of polyline: Polyline, halfWidth h: CGFloat) -> [[CGPoint]] {
        let points = polyline.points
        var pieces: [[CGPoint]] = []
        guard points.count > 1 else {
            // A subpath that goes nowhere shows only its caps.
            let p = points[0]
            switch style.lineCap {
            case .round: pieces.append(circle(p, h))
            case .square: pieces.append([
                CGPoint(x: p.x - h, y: p.y - h), CGPoint(x: p.x + h, y: p.y - h),
                CGPoint(x: p.x + h, y: p.y + h), CGPoint(x: p.x - h, y: p.y + h),
            ])
            default: break
            }
            return pieces
        }
        let count = points.count
        let segments = polyline.closed ? count : count - 1
        func direction(_ i: Int) -> CGPoint {
            let a = points[i % count], b = points[(i + 1) % count]
            let d = Self.distance(a, b)
            return CGPoint(x: (b.x - a.x) / d, y: (b.y - a.y) / d)
        }
        for i in 0 ..< segments {
            var a = points[i], b = points[(i + 1) % count]
            let d = direction(i)
            if !polyline.closed, style.lineCap == .square {
                if i == 0 { a = CGPoint(x: a.x - d.x * h, y: a.y - d.y * h) }
                if i == segments - 1 { b = CGPoint(x: b.x + d.x * h, y: b.y + d.y * h) }
            }
            let n = CGPoint(x: -d.y * h, y: d.x * h)
            pieces.append([
                CGPoint(x: a.x + n.x, y: a.y + n.y), CGPoint(x: b.x + n.x, y: b.y + n.y),
                CGPoint(x: b.x - n.x, y: b.y - n.y), CGPoint(x: a.x - n.x, y: a.y - n.y),
            ])
        }
        // Joins, at every corner: the inner corners of a closed subpath too.
        let corners = polyline.closed ? Array(0 ..< count) : Array(1 ..< max(count - 1, 1))
        for i in corners {
            let p = points[i]
            let d0 = direction((i + count - 1) % count), d1 = direction(i)
            let cross = d0.x * d1.y - d0.y * d1.x
            let dot = d0.x * d1.x + d0.y * d1.y
            if abs(cross) < 1e-9, dot > 0 { continue }
            // A turn whose round corner strays less than the tolerance from its chord is cut there: most of a
            // flattened curve's, which a circle each made most of the outline.
            let isSlight = dot > 0 && h * (1 - ((1 + dot) / 2).squareRoot()) < tolerance
            if style.lineJoin == .round, !isSlight {
                pieces.append(circle(p, h))
                continue
            }
            // The outer side of the turn.
            let s: CGFloat = cross > 0 ? -1 : 1
            let n0 = CGPoint(x: -d0.y * s, y: d0.x * s), n1 = CGPoint(x: -d1.y * s, y: d1.x * s)
            var piece = [p, CGPoint(x: p.x + n0.x * h, y: p.y + n0.y * h)]
            let cosine = n0.x * n1.x + n0.y * n1.y
            if style.lineJoin == .miter, cosine > -1 + 1e-9 {
                // The miter's length over the line's width is 1 / sin(θ/2),
                // θ the angle between the segments: sqrt(2 / (1 + cos)) with
                // cos taken between the normals.
                let ratio = (2 / (1 + cosine)).squareRoot()
                if ratio <= style.miterLimit {
                    let k = h / (1 + cosine)
                    piece.append(CGPoint(x: p.x + (n0.x + n1.x) * k, y: p.y + (n0.y + n1.y) * k))
                }
            }
            piece.append(CGPoint(x: p.x + n1.x * h, y: p.y + n1.y * h))
            pieces.append(piece)
        }
        if !polyline.closed, style.lineCap == .round {
            pieces.append(circle(points[0], h))
            pieces.append(circle(points[count - 1], h))
        }
        return pieces
    }

    private func circle(_ center: CGPoint, _ radius: CGFloat) -> [CGPoint] {
        // Enough sides that no chord leaves the circle by more than the
        // tolerance.
        let sides = min(max(Int((CGFloat.pi / acos(max(1 - tolerance / radius, -1))).rounded(.up)), 8), 256)
        return (0 ..< sides).map { i in
            let angle = 2 * CGFloat.pi * CGFloat(i) / CGFloat(sides)
            return CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
        }
    }

    private static func addPolygon(_ polygon: [CGPoint], to path: inout Path) {
        guard polygon.count > 2 else { return }
        var area: CGFloat = 0
        for i in polygon.indices {
            let a = polygon[i], b = polygon[(i + 1) % polygon.count]
            area += a.x * b.y - b.x * a.y
        }
        guard abs(area) > 1e-12 else { return }
        // Wound as CoreGraphics winds a stroke's outline (negative area, y down), and closed by a
        // line back to its start before the close: a 0.7-point line from (x, 0) down to (x, b) is
        // `x-h 0 m x-h b l x+h b l x+h 0 l x-h 0 l h` (TimingCurves' grid, SWIFTUI_PRINT_TREE in
        // oracle run 49976586837).
        let ordered = area < 0 ? polygon : polygon.reversed()
        path.move(to: ordered[0])
        for p in ordered.dropFirst() { path.addLine(to: p) }
        path.addLine(to: ordered[0])
        path.closeSubpath()
    }

    private static func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        ((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y)).squareRoot()
    }
}
#endif
