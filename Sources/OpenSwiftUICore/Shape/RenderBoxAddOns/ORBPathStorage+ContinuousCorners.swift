//
//  ORBPathStorage+ContinuousCorners.swift
//  OpenSwiftUICore
//
//  An add-on to OpenRenderBox, kept in this fork: the continuous rounded corner as iOS 18 draws a
//  rounded rectangle that IS a path (a RoundedRectangle, `Path(roundedRect:)`), measured on the
//  oracle's pixels. Where Apple's RenderBox is not linked it replaces OpenRenderBox's
//  `fixedRoundedRectContinuous` expansion for such a path. A rounded rectangle appended to a path
//  with more in it stays OpenRenderBox's element, expanded as SwiftUI prints it (the classic
//  corner, 1.52866 radii: BoardView's cells, SWIFTUI_PRINT_TREE in oracle run 49976586837).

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

    /// How much of a circular corner one is that has `room` radii of edge on its roomier side: all of it
    /// where neither side has more than the radius (a square whose radius is half its side is a circle on
    /// iOS: the round buttons and covers of Skailer's own iPhone screenshots), none from a third more on,
    /// where the measured corner holds (60 points on a 160-point square). In between is not measured.
    static func roundness(room: CGFloat) -> CGFloat {
        max(0, min(1, 1 - (room - 1) * 3))
    }

    /// A circular corner in the same three cubics, up to its diagonal: the transition's two control points
    /// and its end, and the middle arc's first control point.
    static let circular: (control1: CGPoint, control2: CGPoint, arcStart: CGPoint, arcControl: CGPoint) = {
        let sine = 1 - arcStartAlong
        let angle = asin(sine), cosine = cos(angle)
        let handle = 4 / 3 * tan(angle / 4), middle = 4 / 3 * tan((.pi / 2 - 2 * angle) / 4)
        let arcStart = CGPoint(x: 1 - sine, y: 1 - cosine)
        return (
            CGPoint(x: 1 - handle, y: 0),
            CGPoint(x: arcStart.x + handle * cosine, y: arcStart.y - handle * sine),
            arcStart,
            CGPoint(x: arcStart.x - middle * cosine, y: arcStart.y + middle * sine)
        )
    }()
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
            typealias K = ContinuousCorner
            let inRoom = room(corner, previous, vertical: inVertical), outRoom = room(corner, next, vertical: !inVertical)
            let a = K.transition(room: inRoom)
            let b = K.transition(room: outRoom)
            let roundness = K.roundness(room: max(inRoom, outRoom))
            func mix(_ along: CGFloat, _ off: CGFloat, _ circular: CGPoint) -> CGPoint {
                CGPoint(x: along + (circular.x - along) * roundness, y: off + (circular.y - off) * roundness)
            }
            // Each point `along` the edge it is by and `off` it: the corner's second half mirrors its first.
            func half(_ t: (start: CGFloat, control1: CGFloat, control2: CGFloat)) -> [CGPoint] {
                [mix(t.start, 0, CGPoint(x: 1, y: 0)), mix(t.control1, 0, K.circular.control1), mix(t.control2, K.lift, K.circular.control2)]
            }
            let arcStart = mix(K.arcStartAlong, K.arcStartOff, K.circular.arcStart)
            let arcControl = mix(K.arcControlAlong, K.arcControlOff, K.circular.arcControl)
            let reached = half(a).map { point($0.x, $0.y) }, left = half(b).map { point($0.y, $0.x) }
            add(.addLineToPoint, [reached[0]])
            add(.addCurveToPoint, [reached[1], reached[2], point(arcStart.x, arcStart.y)])
            add(.addCurveToPoint, [point(arcControl.x, arcControl.y), point(arcControl.y, arcControl.x), point(arcStart.y, arcStart.x)])
            add(.addCurveToPoint, [left[2], left[1], left[0]])
        }
        add(.closeSubpath, [])
    }
}
#endif
