//
//  TextStyleNonDarwin.swift
//  OpenSwiftUICore
//
//  Status: Non-Darwin only. CoreText answers this on Apple platforms
//  (`CTFontDescriptorGetTextStyleSize`).

#if !(canImport(CoreText) && canImport(Darwin))
package import Foundation

extension Font.TextStyle {
    /// The point size and weight of this text style at `dynamicTypeSize`.
    ///
    /// At the default size (`.large`) these are the sizes and weights Apple's Human Interface
    /// Guidelines publish for iOS. At other sizes every style is scaled by the ratio `body` has at
    /// that size, rounded to a point: an approximation, which the published per-style tables replace
    /// when they are needed.
    package func nonDarwinMetrics(_ dynamicTypeSize: DynamicTypeSize) -> (pointSize: CGFloat, weight: CGFloat) {
        let (size, weight): (CGFloat, CGFloat) = switch self {
        case .largeTitle: (34, 0)
        case .title: (28, 0)
        case .title2: (22, 0)
        case .title3: (20, 0)
        case .headline: (17, Font.Weight.semibold.value)
        case .subheadline: (15, 0)
        case .body: (17, 0)
        case .callout: (16, 0)
        case .footnote: (13, 0)
        case .caption: (12, 0)
        case .caption2: (11, 0)
        default: (17, 0)
        }
        let body = Self.bodySize(dynamicTypeSize)
        return (body == 17 ? size : (size * body / 17).rounded(), weight)
    }

    /// The weight of the style emphasized, where it is not semibold: the Human Interface Guidelines' table of iOS
    /// text styles gives bold to the titles but the third (motu's recording of Harbour, run 51474481705: its
    /// `.largeTitle.bold()` is as heavy as a navigation bar's large title).
    package var emphasizedWeight: CGFloat? {
        switch self {
        case .largeTitle, .title, .title2: Font.Weight.bold.value
        default: nil
        }
    }

    private static func bodySize(_ dynamicTypeSize: DynamicTypeSize) -> CGFloat {
        switch dynamicTypeSize {
        case .xSmall: 14
        case .small: 15
        case .medium: 16
        case .large: 17
        case .xLarge: 19
        case .xxLarge: 21
        case .xxxLarge: 23
        case .accessibility1: 28
        case .accessibility2: 33
        case .accessibility3: 40
        case .accessibility4: 47
        case .accessibility5: 53
        }
    }
}
#endif
