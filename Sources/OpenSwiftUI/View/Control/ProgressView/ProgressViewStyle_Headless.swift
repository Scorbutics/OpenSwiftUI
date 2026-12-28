//
//  ProgressViewStyle_Headless.swift
//  OpenSwiftUI
//
//  Status: WIP
//
//  Off Darwin there is no UIProgressView or UIActivityIndicatorView to host: the phone's progress
//  views are drawn as views, as the oracle measures UIKit's (iOS 18).
//  - Linear: a 4-point capsule across the width offered, the system's fill, and over it a capsule of
//    the tint (the accent colour) as long as the fraction completed.
//  - Circular: the medium activity indicator, 20 × 20 points: eight rounded spokes 2.5 points wide
//    from 3.5 to 9.83 points out, the secondary label colour at the opacities it has at rest (its
//    value, 1, is AccessibilityProgressViewModifier's).

#if !canImport(Darwin)
import Foundation
@_spi(Headless) import OpenSwiftUICore

struct HeadlessLinearProgressView: View {
    var fractionCompleted: Double?

    var tint: Color?

    static let height: CGFloat = 4

    /// The track: the system's fill (120, 120, 128) at 20%, as the slider's track.
    static let track = Color(_light: Color(red: 120 / 255, green: 120 / 255, blue: 128 / 255, opacity: 0.2), dark: Color(red: 120 / 255, green: 120 / 255, blue: 128 / 255, opacity: 0.36))

    var body: some View {
        GeometryReader { geometry in
            let fraction = CGFloat(min(max(fractionCompleted ?? 0, 0), 1))
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Self.track)
                Capsule()
                    .fill(tint ?? .accentColor)
                    .frame(width: geometry.size.width * fraction)
            }
            .frame(width: geometry.size.width, height: Self.height, alignment: .leading)
        }
        .frame(height: Self.height)
    }
}

struct HeadlessCircularProgressView: View {
    var tint: Color?

    static let size: CGFloat = 20

    static let spokeWidth: CGFloat = 2.5

    static let inner: CGFloat = 3.5

    static let outer: CGFloat = 9.83

    /// Each spoke's opacity, clockwise from the one pointing right: the indicator at rest, before any
    /// turn (as the oracle freezes it): darkest pointing left, four lighter behind it clockwise, an
    /// even step apart, and three at the floor.
    static let opacities: [Double] = [0.164, 0.251, 0.338, 0.426, 0.508, 0.164, 0.164, 0.164]

    /// The secondary label colour, the spokes' with no tint.
    static let color = Color(_light: Color(red: 60 / 255, green: 60 / 255, blue: 67 / 255), dark: Color(red: 235 / 255, green: 235 / 255, blue: 245 / 255))

    var body: some View {
        ZStack {
            ForEach(0 ..< 8, id: \.self) { index in
                Self.spoke(index)
                    .fill((tint ?? Self.color).opacity(Self.opacities[index]))
            }
        }
        .frame(width: Self.size, height: Self.size)
    }

    private static func spoke(_ index: Int) -> Path {
        let center = size / 2
        let rect = CGRect(x: inner, y: -spokeWidth / 2, width: outer - inner, height: spokeWidth)
        let angle = CGFloat(index) * .pi / 4
        let transform = CGAffineTransform(translationX: center, y: center).rotated(by: angle)
        return Path(roundedRect: rect, cornerRadius: spokeWidth / 2).applying(transform)
    }
}
#endif
