//
//  TextStyleNonDarwin.swift
//  OpenSwiftUICore
//
//  Status: Non-Darwin only. CoreText answers this on Apple platforms
//  (`CTFontDescriptorGetTextStyleSize`).

#if !(canImport(CoreText) && canImport(Darwin))
package import Foundation

extension Font.TextStyle {
    /// The point size and weight of this text style at `dynamicTypeSize`: the sizes iOS 18.5 answers for each (motu's
    /// oracle/metrics, ios-metrics run 51493306308), which are the ones the Human Interface Guidelines publish.
    package func nonDarwinMetrics(_ dynamicTypeSize: DynamicTypeSize) -> (pointSize: CGFloat, weight: CGFloat) {
        // From extra small to accessibility 5.
        let sizes: [CGFloat] = switch self {
        case .largeTitle: [31, 32, 33, 34, 36, 38, 40, 44, 48, 52, 56, 60]
        case .title: [25, 26, 27, 28, 30, 32, 34, 38, 43, 48, 53, 58]
        case .title2: [19, 20, 21, 22, 24, 26, 28, 34, 39, 44, 50, 56]
        case .title3: [17, 18, 19, 20, 22, 24, 26, 31, 37, 43, 49, 55]
        case .headline: [14, 15, 16, 17, 19, 21, 23, 28, 33, 40, 47, 53]
        case .subheadline: [12, 13, 14, 15, 17, 19, 21, 25, 30, 36, 42, 49]
        case .body: [14, 15, 16, 17, 19, 21, 23, 28, 33, 40, 47, 53]
        case .callout: [13, 14, 15, 16, 18, 20, 22, 26, 32, 38, 44, 51]
        case .footnote: [12, 12, 12, 13, 15, 17, 19, 23, 27, 33, 38, 44]
        case .caption: [11, 11, 11, 12, 14, 16, 18, 22, 26, 32, 37, 43]
        case .caption2: [11, 11, 11, 11, 13, 15, 17, 20, 24, 29, 34, 40]
        default: [14, 15, 16, 17, 19, 21, 23, 28, 33, 40, 47, 53]
        }
        let index = DynamicTypeSize.allCases.firstIndex(of: dynamicTypeSize) ?? 3
        return (sizes[index], self == .headline ? Font.Weight.semibold.value : 0)
    }

    /// The weight of the style emphasized, where it is not semibold: the Human Interface Guidelines' table of iOS
    /// text styles gives bold to the titles but the third (motu's recording of Harbour, run 51474481705: its
    /// `.largeTitle.bold()` is as heavy as a navigation bar's large title).
    package var emphasizedWeight: CGFloat? {
        switch self {
        case .largeTitle, .title, .title2: Font.Weight.bold.value
        // Measured: `.headline.bold()` is as wide as the headline (motu's ios-metrics run 51493306308).
        case .headline: Font.Weight.semibold.value
        default: nil
        }
    }
}
#endif
