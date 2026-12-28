//
//  HeadlessPathDataTests.swift
//  OpenSwiftUITests

#if !canImport(Darwin)
import Foundation
import OpenSwiftUI
import OpenSwiftUICore
import Testing

struct HeadlessPathDataTests {
    /// The path data element by element, each number as Swift prints a rounded `Double`.
    private func reference(_ path: Path, _ transform: CGAffineTransform) -> String {
        func format(_ point: CGPoint) -> String {
            let p = point.applying(transform)
            func number(_ value: CGFloat) -> String {
                let rounded = (value * 1000).rounded() / 1000
                return rounded == rounded.rounded() ? String(Int(rounded)) : String(Double(rounded))
            }
            return "\(number(p.x)) \(number(p.y))"
        }
        var data: [String] = []
        path.forEach { element in
            switch element {
            case let .move(to: p): data.append("M\(format(p))")
            case let .line(to: p): data.append("L\(format(p))")
            case let .quadCurve(to: p, control: c): data.append("Q\(format(c)) \(format(p))")
            case let .curve(to: p, control1: c1, control2: c2): data.append("C\(format(c1)) \(format(c2)) \(format(p))")
            case .closeSubpath: data.append("Z")
            }
        }
        return data.joined(separator: " ")
    }

    private var drawn: Path {
        var path = Path()
        path.move(to: CGPoint(x: -0.0004, y: 0.001))
        path.addLine(to: CGPoint(x: 1.05, y: -12.345678))
        path.addQuadCurve(to: CGPoint(x: 100, y: 20.1), control: CGPoint(x: 0.9996, y: 3))
        path.addCurve(to: CGPoint(x: 1234567.891, y: 7), control1: CGPoint(x: 1.0 / 3, y: 2.0 / 3), control2: .zero)
        path.closeSubpath()
        return path
    }

    @Test
    func pathsAreWrittenAsTheirElements() {
        let rect = CGRect(x: 3.3, y: -4.25, width: 120.5, height: 44)
        let paths = [
            Path(), Path(rect), Path(ellipseIn: rect), drawn,
            Path(roundedRect: rect, cornerRadius: 12, style: .circular),
            Path(roundedRect: rect, cornerRadius: 12, style: .continuous),
        ]
        let transforms = [
            CGAffineTransform.identity,
            CGAffineTransform(translationX: 16, y: 301.0 / 3),
            CGAffineTransform(scaleX: 0.93, y: 0.93).concatenating(CGAffineTransform(translationX: -7.7, y: 0.05)),
        ]
        for path in paths {
            // Twice: written, then from the cache, at each place.
            for transform in transforms + transforms {
                #expect(HeadlessPathData.svg(path, transform: transform) == reference(path, transform))
            }
        }
    }

    @Test
    func aPathChangedAfterItWasWrittenIsWrittenAsItIs() {
        var path = drawn
        _ = HeadlessPathData.svg(path, transform: .identity)
        path.addLine(to: CGPoint(x: 5, y: 6))
        #expect(HeadlessPathData.svg(path, transform: .identity) == reference(path, .identity))
    }
}
#endif
