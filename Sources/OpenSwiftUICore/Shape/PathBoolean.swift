//
//  PathBoolean.swift
//  OpenSwiftUICore
//
//  Written for the headless (non-Darwin) build (MIT).
//
//  Boolean operations on paths, evaluated without a render server. Both paths
//  are flattened to polygons (curves sampled finely); the plane is then cut
//  into horizontal slabs at every vertex and every crossing of two edges, so
//  that inside a slab no edges cross. Within a slab the edges are ordered left
//  to right, the winding of each operand is accumulated across them, and each
//  run where the operation's result is inside becomes one trapezoid. The
//  trapezoids do not overlap and share their orientation, so the result fills
//  the same under the even-odd and the non-zero rule, as the API promises.

package import OpenCoreGraphicsShims

extension Path {
    /// The boolean operations `booleanOperation(_:eoFill:op:)` encodes:
    /// 1 intersection, 2 union, 3 subtracting, 4 symmetric difference,
    /// 5 line intersection, 6 line subtraction.
    package func headlessBoolean(_ other: Path, eoFill: Bool, op: UInt8) -> Path {
        let lhs = PathPolygons(self)
        let rhs = PathPolygons(other)
        switch op {
        case 5, 6:
            return lhs.clippedLines(by: rhs, eoFill: eoFill, keepInside: op == 5)
        default:
            return PathPolygons.fill(lhs, rhs, eoFill: eoFill) { a, b in
                switch op {
                case 1: a && b
                case 2: a || b
                case 3: a && !b
                default: a != b
                }
            }
        }
    }
}

/// A path flattened to polylines.
private struct PathPolygons {
    struct Contour {
        var points: [CGPoint]
        var closed: Bool
    }

    var contours: [Contour] = []

    init(_ path: Path) {
        var current: [CGPoint] = []
        var start = CGPoint.zero
        func finish(closed: Bool) {
            if current.count > 1 { contours.append(Contour(points: current, closed: closed)) }
            current = []
        }
        path.forEach { element in
            switch element {
            case let .move(to: p):
                finish(closed: false)
                start = p
                current = [p]
            case let .line(to: p):
                if current.isEmpty { current = [start] }
                current.append(p)
            case let .quadCurve(to: p, control: c):
                if current.isEmpty { current = [start] }
                let p0 = current[current.count - 1]
                let n = Self.steps(p0, c, p)
                for i in 1 ... n {
                    let t = CGFloat(i) / CGFloat(n), u = 1 - t
                    current.append(CGPoint(
                        x: u * u * p0.x + 2 * u * t * c.x + t * t * p.x,
                        y: u * u * p0.y + 2 * u * t * c.y + t * t * p.y
                    ))
                }
            case let .curve(to: p, control1: c1, control2: c2):
                if current.isEmpty { current = [start] }
                let p0 = current[current.count - 1]
                let n = Self.steps(p0, c1, c2, p)
                for i in 1 ... n {
                    let t = CGFloat(i) / CGFloat(n), u = 1 - t
                    let a = u * u * u, b = 3 * u * u * t, c = 3 * u * t * t, d = t * t * t
                    current.append(CGPoint(
                        x: a * p0.x + b * c1.x + c * c2.x + d * p.x,
                        y: a * p0.y + b * c1.y + c * c2.y + d * p.y
                    ))
                }
            case .closeSubpath:
                finish(closed: true)
                current = [start]
            }
        }
        finish(closed: false)
    }

    /// Segments for a curve through these control points: about one per
    /// quarter point of its control polygon's length.
    static func steps(_ points: CGPoint...) -> Int {
        var length: CGFloat = 0
        for i in 1 ..< points.count {
            length += hypot(points[i].x - points[i - 1].x, points[i].y - points[i - 1].y)
        }
        return min(256, max(4, Int((length * 4).rounded(.up))))
    }

    /// Every edge of the contours, each assumed closed.
    var edges: [(CGPoint, CGPoint)] {
        var edges: [(CGPoint, CGPoint)] = []
        for contour in contours {
            let points = contour.points
            for i in points.indices {
                let a = points[i], b = points[(i + 1) % points.count]
                if a != b { edges.append((a, b)) }
            }
        }
        return edges
    }

    /// Whether `point` is inside, under the given fill rule.
    func contains(_ point: CGPoint, edges: [(CGPoint, CGPoint)], eoFill: Bool) -> Bool {
        var winding = 0
        for (a, b) in edges where (a.y <= point.y) != (b.y <= point.y) {
            let x = a.x + (point.y - a.y) / (b.y - a.y) * (b.x - a.x)
            if x > point.x { winding += b.y > a.y ? 1 : -1 }
        }
        return eoFill ? winding & 1 != 0 : winding != 0
    }

    // MARK: Fill operations

    static func fill(_ lhs: PathPolygons, _ rhs: PathPolygons, eoFill: Bool, inside: (Bool, Bool) -> Bool) -> Path {
        struct Edge {
            var a: CGPoint, b: CGPoint
            var operand: Int
            var direction: Int
            func x(at y: CGFloat) -> CGFloat {
                a.x + (y - a.y) / (b.y - a.y) * (b.x - a.x)
            }
        }
        var edges: [Edge] = []
        for (operand, polygons) in [lhs, rhs].enumerated() {
            for (a, b) in polygons.edges where a.y != b.y {
                edges.append(a.y < b.y
                    ? Edge(a: a, b: b, operand: operand, direction: 1)
                    : Edge(a: b, b: a, operand: operand, direction: -1))
            }
        }
        guard !edges.isEmpty else { return Path() }
        var ys = Set<CGFloat>()
        for edge in edges {
            ys.insert(edge.a.y)
            ys.insert(edge.b.y)
        }
        // Where two edges cross, a slab must end: within a slab, edges keep their order.
        for i in edges.indices {
            for j in edges.index(after: i) ..< edges.endIndex {
                let e = edges[i], f = edges[j]
                let top = max(e.a.y, f.a.y), bottom = min(e.b.y, f.b.y)
                guard top < bottom else { continue }
                let d0 = e.x(at: top) - f.x(at: top), d1 = e.x(at: bottom) - f.x(at: bottom)
                if (d0 < 0 && d1 > 0) || (d0 > 0 && d1 < 0) {
                    ys.insert(top + (bottom - top) * d0 / (d0 - d1))
                }
            }
        }
        let levels = ys.sorted()
        var result = Path()
        let epsilon: CGFloat = 1e-9
        for k in 0 ..< levels.count - 1 {
            let y0 = levels[k], y1 = levels[k + 1]
            guard y1 - y0 > epsilon else { continue }
            let ym = (y0 + y1) / 2
            let spanning = edges
                .filter { $0.a.y <= y0 + epsilon && $0.b.y >= y1 - epsilon }
                .sorted { $0.x(at: ym) < $1.x(at: ym) }
            var winding = [0, 0]
            var runStart: Edge?
            for edge in spanning {
                let before = inside(Self.filled(winding[0], eoFill), Self.filled(winding[1], eoFill))
                winding[edge.operand] += edge.direction
                let after = inside(Self.filled(winding[0], eoFill), Self.filled(winding[1], eoFill))
                if !before, after {
                    runStart = edge
                } else if before, !after, let left = runStart {
                    result.move(to: CGPoint(x: left.x(at: y0), y: y0))
                    result.addLine(to: CGPoint(x: edge.x(at: y0), y: y0))
                    result.addLine(to: CGPoint(x: edge.x(at: y1), y: y1))
                    result.addLine(to: CGPoint(x: left.x(at: y1), y: y1))
                    result.closeSubpath()
                    runStart = nil
                }
            }
        }
        return result
    }

    static func filled(_ winding: Int, _ eoFill: Bool) -> Bool {
        eoFill ? winding & 1 != 0 : winding != 0
    }

    // MARK: Line operations

    /// The lines of these contours inside (or outside) `other`'s fill, as open
    /// subpaths where they are cut and closed where a closed contour is kept whole.
    func clippedLines(by other: PathPolygons, eoFill: Bool, keepInside: Bool) -> Path {
        let otherEdges = other.edges
        var result = Path()
        for contour in contours {
            var points = contour.points
            if contour.closed, let first = points.first { points.append(first) }
            var pieces: [[CGPoint]] = []
            var current: [CGPoint] = []
            var cut = false
            for i in 0 ..< points.count - 1 {
                let a = points[i], b = points[i + 1]
                var ts: [CGFloat] = [0, 1]
                for (c, d) in otherEdges {
                    if let t = Self.crossing(a, b, c, d) { ts.append(t) }
                }
                ts.sort()
                for j in 0 ..< ts.count - 1 where ts[j + 1] - ts[j] > 1e-9 {
                    let p = Self.lerp(a, b, ts[j]), q = Self.lerp(a, b, ts[j + 1])
                    let kept = other.contains(Self.lerp(p, q, 0.5), edges: otherEdges, eoFill: eoFill) == keepInside
                    if kept {
                        if current.isEmpty { current = [p] }
                        current.append(q)
                    } else {
                        cut = true
                        if current.count > 1 { pieces.append(current) }
                        current = []
                    }
                }
            }
            if current.count > 1 { pieces.append(current) }
            for piece in pieces {
                result.move(to: piece[0])
                for point in piece.dropFirst() { result.addLine(to: point) }
                if contour.closed, !cut { result.closeSubpath() }
            }
        }
        return result
    }

    static func lerp(_ a: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGPoint {
        CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
    }

    /// Where segment ab crosses segment cd, as a fraction of ab.
    static func crossing(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint, _ d: CGPoint) -> CGFloat? {
        let r = CGPoint(x: b.x - a.x, y: b.y - a.y), s = CGPoint(x: d.x - c.x, y: d.y - c.y)
        let denominator = r.x * s.y - r.y * s.x
        guard abs(denominator) > 1e-12 else { return nil }
        let t = ((c.x - a.x) * s.y - (c.y - a.y) * s.x) / denominator
        let u = ((c.x - a.x) * r.y - (c.y - a.y) * r.x) / denominator
        guard t > 0, t < 1, u >= 0, u <= 1 else { return nil }
        return t
    }
}
