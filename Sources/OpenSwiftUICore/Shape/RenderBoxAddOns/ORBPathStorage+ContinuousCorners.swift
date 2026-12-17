//
//  ORBPathStorage+ContinuousCorners.swift
//  OpenSwiftUICore
//
//  An add-on to OpenRenderBox, kept in this fork: the continuous rounded corner as iOS 18 draws it,
//  measured on the oracle. It replaces OpenRenderBox's own `fixedRoundedRectContinuous` and
//  `unevenRoundedRectContinuous` expansions where Apple's RenderBox is not linked.

#if !OPENSWIFTUI_RENDERBOX
package import Foundation
package import OpenRenderBoxShims
package import OpenCoreGraphicsShims

/// The continuous corner, in units of the corner's radius.
///
/// Measured, not derived: `LabProbes.CornerProbe` draws continuous rounded rectangles solid over
/// white on the oracle (iOS 18.5, 3x; runs 49952416195 and 49957679281), each row's coverage traced
/// to the inset of the edge, and these coefficients fitted to the traces of radii 10 to 40 points
/// (largest error 0.11 device pixel, the anti-aliasing noise of a circular corner traced the same
/// way).
///
/// A corner runs from a point on its incoming edge to one on its outgoing edge in three cubics:
/// a transition off the edge, a middle arc symmetric about the corner's diagonal, and a
/// transition onto the next edge. In a corner frame where `(u, v)` is `u` radii along the
/// incoming edge and `v` along the outgoing one, both from the vertex:
///
///     (a, 0) → [(b, 0), (c, f)] → (d, e) → [(g, h), (h, g)] → (e, d) → [(f, c), (0, b)] → (0, a)
package enum ContinuousCorner {
    /// How far along its edge the transition begins, unsqueezed.
    static let start: CGFloat = 1.79516
    static let control1: CGFloat = 1.00407
    static let control2: CGFloat = 0.83203
    /// The transition's second control point leaves the edge by this much.
    static let lift: CGFloat = 0.01257
    /// Where the middle arc begins: `d` along the edge, `e` off it.
    static let arcStartAlong: CGFloat = 0.63268
    static let arcStartOff: CGFloat = 0.07778
    /// The middle arc's first control point.
    static let arcControlAlong: CGFloat = 0.38517
    static let arcControlOff: CGFloat = 0.15883

    /// A transition with only one radius of edge to run on: fitted to radii past half the shorter
    /// side, which the corner's radius is clamped to as a circular corner's is (30 and 50 points on
    /// 50- and 60-point sides, largest error 0.67 device pixel).
    static let squeezed: (start: CGFloat, control1: CGFloat, control2: CGFloat) = (0.9656, 0.9656, 0.7219)

    /// A transition's start and along-edge control points when it has `room` radii of edge to run
    /// on. Between one radius and ``start`` they move linearly from ``squeezed`` to the unsqueezed
    /// values: the oracle confirms both ends; in between it was measured once (a 60-point radius
    /// on a 160-point square), which this matches from a twelfth of a point off the edge on and
    /// misses by up to 8 points right where the transition leaves the edge.
    static func transition(room: CGFloat) -> (start: CGFloat, control1: CGFloat, control2: CGFloat) {
        guard room < start else { return (start, control1, control2) }
        let t = max(0, min(1, (room - 1) / (start - 1)))
        func mix(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * t }
        return (mix(squeezed.start, start), mix(squeezed.control1, control1), mix(squeezed.control2, control2))
    }
}

extension ORBPath.Storage {
    /// Appends a continuous rounded rectangle with the same corner size at every corner, the
    /// radii clamped to half the shorter side.
    package func appendContinuousRoundedRect(
        _ rect: CGRect,
        cornerSize: CGSize,
        transform: CGAffineTransform = .identity
    ) {
        let rect = rect.standardized
        let limit = min(rect.width, rect.height) / 2
        let rx = min(max(cornerSize.width, 0), limit)
        let ry = min(max(cornerSize.height, 0), limit)
        appendContinuousRoundedRect(rect, radii: Array(repeating: CGSize(width: rx, height: ry), count: 4), transform: transform)
    }

    /// Appends a continuous rounded rectangle with a radius per corner (top left, top right,
    /// bottom right, bottom left). Radii that overlap along an edge are scaled down together, all
    /// by the same factor (not measured on the oracle: the samples set none).
    package func appendContinuousRoundedRect(
        _ rect: CGRect,
        topLeft: CGFloat, topRight: CGFloat, bottomRight: CGFloat, bottomLeft: CGFloat,
        transform: CGAffineTransform = .identity
    ) {
        let rect = rect.standardized
        var radii = [topLeft, topRight, bottomRight, bottomLeft].map { max($0, 0) }
        let sums = [(radii[0] + radii[1], rect.width), (radii[1] + radii[2], rect.height),
                    (radii[2] + radii[3], rect.width), (radii[3] + radii[0], rect.height)]
        let factor = sums.reduce(CGFloat(1)) { $1.0 > $1.1 && $1.0 > 0 ? min($0, $1.1 / $1.0) : $0 }
        radii = radii.map { $0 * factor }
        appendContinuousRoundedRect(rect, radii: radii.map { CGSize(width: $0, height: $0) }, transform: transform)
    }

    /// `radii` top left, top right, bottom right, bottom left, each its horizontal and vertical
    /// radius. Starts at the middle of the right edge and runs clockwise (y down), as
    /// OpenRenderBox's own rounded rectangles do.
    private func appendContinuousRoundedRect(_ rect: CGRect, radii: [CGSize], transform: CGAffineTransform) {
        func add(_ element: ORBPath.Element, _ points: [CGPoint]) {
            var values: [CGFloat] = []
            for point in points {
                let p = point.applying(transform)
                values += [p.x, p.y]
            }
            values.withUnsafeBufferPointer { self.append(element: element, points: $0.baseAddress, userInfo: nil) }
        }
        if radii.allSatisfy({ $0.width == 0 || $0.height == 0 }) {
            add(.moveToPoint, [CGPoint(x: rect.maxX, y: rect.minY)])
            add(.addLineToPoint, [CGPoint(x: rect.maxX, y: rect.maxY)])
            add(.addLineToPoint, [CGPoint(x: rect.minX, y: rect.maxY)])
            add(.addLineToPoint, [CGPoint(x: rect.minX, y: rect.minY)])
            add(.closeSubpath, [])
            return
        }
        // Visited bottom right, bottom left, top left, top right: each corner's vertex, the
        // direction back along the edge it is reached by, and the direction of the edge it leaves by.
        let corners = [2, 3, 0, 1]
        let vertices = [CGPoint(x: rect.maxX, y: rect.maxY), CGPoint(x: rect.minX, y: rect.maxY),
                        CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY)]
        let incoming = [CGPoint(x: 0, y: -1), CGPoint(x: 1, y: 0), CGPoint(x: 0, y: 1), CGPoint(x: -1, y: 0)]
        let outgoing = [CGPoint(x: -1, y: 0), CGPoint(x: 0, y: -1), CGPoint(x: 1, y: 0), CGPoint(x: 0, y: 1)]
        // Even visits arrive along a vertical edge, odd ones along a horizontal one.
        func radius(_ corner: Int, vertical: Bool) -> CGFloat {
            vertical ? radii[corner].height : radii[corner].width
        }
        /// The radii of edge a corner's transition may run on: its share of the edge, by radius.
        func room(_ corner: Int, _ neighbor: Int, vertical: Bool) -> CGFloat {
            let r = radius(corner, vertical: vertical), n = radius(neighbor, vertical: vertical)
            guard r > 0 else { return 0 }
            let length = vertical ? rect.height : rect.width
            return length * r / (r + n) / r
        }
        let rightMiddle = rect.minY + radii[1].height + (rect.height - radii[1].height - radii[2].height) / 2
        add(.moveToPoint, [CGPoint(x: rect.maxX, y: rightMiddle)])
        for index in 0 ..< 4 {
            let corner = corners[index]
            let previous = corners[(index + 3) % 4], next = corners[(index + 1) % 4]
            let inVertical = index % 2 == 0
            let ri = radius(corner, vertical: inVertical), ro = radius(corner, vertical: !inVertical)
            let vertex = vertices[index], u = incoming[index], v = outgoing[index]
            func point(_ a: CGFloat, _ b: CGFloat) -> CGPoint {
                CGPoint(x: vertex.x + u.x * ri * a + v.x * ro * b, y: vertex.y + u.y * ri * a + v.y * ro * b)
            }
            guard ri > 0, ro > 0 else {
                add(.addLineToPoint, [vertex])
                continue
            }
            let a = ContinuousCorner.transition(room: room(corner, previous, vertical: inVertical))
            let b = ContinuousCorner.transition(room: room(corner, next, vertical: !inVertical))
            typealias K = ContinuousCorner
            add(.addLineToPoint, [point(a.start, 0)])
            add(.addCurveToPoint, [point(a.control1, 0), point(a.control2, K.lift), point(K.arcStartAlong, K.arcStartOff)])
            add(.addCurveToPoint, [point(K.arcControlAlong, K.arcControlOff), point(K.arcControlOff, K.arcControlAlong), point(K.arcStartOff, K.arcStartAlong)])
            add(.addCurveToPoint, [point(K.lift, b.control2), point(0, b.control1), point(0, b.start)])
        }
        add(.closeSubpath, [])
    }
}
#endif
