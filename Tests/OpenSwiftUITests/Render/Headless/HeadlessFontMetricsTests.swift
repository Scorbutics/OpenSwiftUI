//
//  HeadlessFontMetricsTests.swift
//  OpenSwiftUITests
//
//  Text set to the widths and lines of the platform's system font, given as a table (motu's oracle/metrics), and what of
//  it needs no table: a paragraph's line spacing, the text styles' sizes.

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUI
@_spi(Headless) @testable import OpenSwiftUICore
import Testing

@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessFontMetricsTests {
    /// "A" is half as wide as its size, "B" as wide as it; at 10 points each has a tenth of the size more, "AB" is a
    /// twentieth closer. A line is as tall as its size; the lines of caption 2 at the
    /// largest type size are 3 points apart.
    private static let table = #"""
    {"characters": "AB", "ascent": 0.8, "descent": 0.2, "capHeight": 0.7,
     "faces": [{"design": "default", "weight": 0, "italic": false, "sizes": [17, 28], "advances": [[5000, 10000], [4000, 9000]],
                "tracking": [[10, 1000], [17, 0]], "display": [[28, 0]], "digit": [6000, 6000]}],
     "kerns": [{"weight": 0, "size": 17, "pairs": {"AB": -500}}],
     "styles": {"caption2": {"accessibility5": [40, 3]}}}
    """#

    private func size<V: View>(_ text: V) throws -> CGSize {
        let renderer = _HeadlessRenderer(rootView: AnyView(text.fixedSize()), width: 400, height: 400, scale: 1)
        let item = try #require(renderer.render().items.first { $0.text != nil })
        return CGSize(width: item.frame[2], height: item.frame[3])
    }

    /// The height of a stack of texts at the largest size, by what is put above and below it.
    private func stackHeight<V: View>(@ViewBuilder _ texts: () -> V) throws -> CGFloat {
        let renderer = _HeadlessRenderer(rootView: AnyView(
            VStack(spacing: 0) {
                Color.red.frame(width: 1, height: 1)
                VStack { texts() }
                Color.red.frame(width: 1, height: 1)
            }.dynamicTypeSize(.accessibility5).fixedSize()
        ), width: 400, height: 400, scale: 1)
        let marks = renderer.render().items.filter { $0.text == nil }.map(\.frame)
        return try #require(marks.last)[1] - (try #require(marks.first))[1] - 1
    }

    private func withTable(_ body: () throws -> Void) throws {
        SystemFontMetrics.current = try JSONDecoder().decode(SystemFontMetrics.self, from: Data(Self.table.utf8))
        defer { SystemFontMetrics.current = nil }
        try body()
    }

    @Test
    func aTableGivesTextItsWidthsAndLines() throws {
        try withTable {
            try #expect(size(Text("A").font(.system(size: 20))).width == ceil(20 * (0.5 - 0.1 * 3 / 11)))
            try #expect(size(Text("AAAA").font(.system(size: 10))).width == 24)
            try #expect(size(Text("BB").font(.system(size: 17))).width == 34)
            // 1.5 less a twentieth, of 17.
            try #expect(size(Text("ABAB").font(.system(size: 17))).width == ceil(17 * 2.9))
            try #expect(size(Text("A\nA").font(.system(size: 20))).height == 40)
            // A style and a size no other test resolves: a font resolved once is kept.
            try #expect(size(Text("A\nA\nA").font(.caption2).dynamicTypeSize(.accessibility5)).height == 40 * 3 + 6)
            // A stack puts it between two texts too.
            try #expect(stackHeight { Text("A").font(.caption2); Text("B").font(.caption2) } == 40 * 2 + 3)
            // And not where a word is cut before its last character ("A" is 16 to 20 wide).
            try #expect(stackHeight { Text("AA").font(.caption2).frame(width: 30) } == 40 * 2)
            try #expect(stackHeight { Text("AAA").font(.caption2).frame(width: 30) } == 40 * 3 + 3)
        }
    }

    @Test
    func aCharacterIsDrawnInTheMiddleOfItsRoom() throws {
        try withTable {
            let renderer = _HeadlessRenderer(rootView: AnyView(Text("BB").font(.system(size: 17)).fixedSize()), width: 400, height: 400, scale: 1)
            let glyphs = try #require(renderer.render().items.first { $0.text != nil }?.glyphs)
            #expect(glyphs.map(\.text) == ["B", "B"])
            #expect(abs(glyphs[1].x - glyphs[0].x - 17) < 0.01)
            #expect(glyphs[0].x > 1)
        }
    }

    @Test
    func lineSpacingIsBetweenTheLinesOnly() throws {
        let one = try size(Text("A")).height, three = try size(Text("A\nA\nA")).height
        try #expect(size(Text("A").lineSpacing(10)).height == one)
        try #expect(size(Text("A\nA\nA").lineSpacing(10)).height == three + 20)
    }

    @Test
    func aTextStylesSizeFollowsItsOwnTable() {
        #expect(Font.TextStyle.largeTitle.nonDarwinMetrics(.accessibility5).pointSize == 60)
        #expect(Font.TextStyle.caption2.nonDarwinMetrics(.xSmall).pointSize == 11)
        #expect(Font.TextStyle.body.nonDarwinMetrics(.large).pointSize == 17)
    }
}
#endif
