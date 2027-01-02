//
//  TextLayoutNonDarwinTests.swift
//  OpenSwiftUICoreTests

#if !canImport(CoreText)
import Foundation
@_spi(ForOpenSwiftUIOnly) @_spi(Private) @testable import OpenSwiftUICore
import Testing

struct TextStyleNonDarwinTests {
    @Test(arguments: [
        (Font.TextStyle.largeTitle, CGFloat(34), CGFloat(0)),
        (.title, 28, 0),
        (.headline, 17, Font.Weight.semibold.value),
        (.body, 17, 0),
        (.footnote, 13, 0),
        (.caption2, 11, 0),
    ])
    func defaultSize(style: Font.TextStyle, pointSize: CGFloat, weight: CGFloat) {
        let metrics = style.nonDarwinMetrics(.large)
        #expect(metrics.pointSize == pointSize)
        #expect(metrics.weight == weight)
    }

    @Test
    func otherSizesScaleWithBody() {
        #expect(Font.TextStyle.body.nonDarwinMetrics(.xxxLarge).pointSize == 23)
        #expect(Font.TextStyle.caption.nonDarwinMetrics(.accessibility5).pointSize == 43)
    }

    @Test(arguments: [
        (CGFloat(-1), CGFloat(100)),
        (Font.Weight.regular.value, 400),
        (Font.Weight.semibold.value, 600),
        (Font.Weight.bold.value, 700),
        (1, 900),
    ])
    func cssWeight(weight: CGFloat, css: CGFloat) {
        #expect(PlatformFontFace.cssWeight(weight) == css)
    }
}

struct TextLayoutNonDarwinTests {
    /// Every character is 10 points wide; a line is 12 above the baseline, 4 below and 2 apart.
    private let measure = NonDarwinTextLayout.Measure(
        advance: { _, text in CGFloat(text.count) * 10 },
        line: { _ in (12, 4, 2) }
    )

    private func layout(
        _ string: String, width: CGFloat = .greatestFiniteMagnitude, lineLimit: Int? = nil, height: CGFloat = .infinity
    ) -> NonDarwinTextLayout {
        NonDarwinTextLayout(NSAttributedString(string: string), width: width, lineLimit: lineLimit, height: height, measure: measure)
    }

    /// Chinese has no spaces: a line is full, a full stop never begins one, and a quotation mark never ends one.
    @Test
    func aLineEndsBetweenIdeographs() {
        func lines(_ text: String, _ width: CGFloat) -> [String] {
            layout(text, width: width).lines.map { $0.fragments.map(\.text).joined(separator: " ") }
        }
        #expect(lines("一二三四五六七。八", 50) == ["一二三四五", "六七。八"])
        #expect(lines("一二三四五。六", 50) == ["一二三四", "五。六"])
        #expect(lines("一二三四“五”六", 50) == ["一二三四", "“五”六"])
        #expect(lines("App 一二三四", 60) == ["App 一二", "三四"])
    }

    /// What follows a tab starts at the next stop, 28 points apart (motu's recording of StrikeOut).
    @Test
    func aTabGoesOnAtTheNextStop() {
        let text = layout("ab\tc \td\t\te")
        #expect(text.lines.count == 1)
        #expect(text.lines[0].fragments.map(\.text) == ["ab", "c", "d", "e"])
        #expect(text.lines[0].fragments.map(\.x) == [0, 28, 56, 112])
        #expect(text.lines[0].width == 122)
    }

    /// A text cut in its middle keeps as much before the ellipsis as after it, one cut at its head its end
    /// (motu's Twenty: "American Ex…al Gold Card").
    @Test(arguments: [(NSLineBreakMode.byTruncatingMiddle, "abcd ef…o pqrst"), (.byTruncatingHead, "… ijklmno pqrst")])
    func cutBeforeItsEnd(mode: NSLineBreakMode, expected: String) {
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = mode
        let string = NSAttributedString(string: "abcd efgh ijklmno pqrst", attributes: [.kitParagraphStyle: style])
        let text = NonDarwinTextLayout(string, width: 155, lineLimit: 1, measure: measure)
        #expect(text.lines[0].fragments.map(\.text).joined(separator: " ") == expected)
        #expect(text.lines[0].width == 150)
    }

    /// A line ends after a hyphen or a slash within a word, not before a number.
    @Test(arguments: [("ID 1A-22-A08-B77", ["ID1A-22-A08-", "B77"]), ("https://ab.org/c", ["https://", "ab.org/c"]), ("a -bcdefghijkl", ["a", "-bcdefghijkl"]), ("abcdefgh.com/0MSEU", ["abcdefgh.com/", "0MSEU"]), ("abcdefg 2026/12/28", ["abcdefg", "2026/12/28"])])
    func linesEndWithinAWord(source: String, expected: [String]) {
        #expect(layout(source, width: 130).lines.map { $0.fragments.map(\.text).joined() } == expected)
    }

    /// A font is found by its name in any case, Courier on lines as high as its size (motu's recording of ClockApp).
    @Test(arguments: ["courier", "Courier", "Courier-Bold"])
    func courierByName(name: String) throws {
        guard PlatformFontFace.appFont(named: "Liberation Mono", weight: 0) != nil else { return }
        let named = try #require(NamedSystemFont(name))
        let font = CTFont(descriptor: CTFontDescriptor(pointSize: 50, weight: named.weight, familyName: named.family))
        #expect(abs(font.lineHeight - 50) < 0.001)
        #expect(abs(font.advance(of: "12") - 60) < 0.1)
        #expect(NamedSystemFont("Courier New")?.family == "Liberation Mono")
    }

    /// Tracking follows every cluster, the last included: "SCORE" tracked 0.8 is 4 pt wider on iOS.
    @Test
    func trackingFollowsEveryCluster() {
        let string = NSAttributedString(string: "SCORE now", attributes: [.kitTracking: CGFloat(0.8)])
        let text = NonDarwinTextLayout(string, width: .greatestFiniteMagnitude, lineLimit: nil, measure: measure)
        // 9 clusters (the space too), each 10 wide and 0.8 after.
        #expect(abs(text.size.width - 97.2) < 1e-9)
        let fragments = text.lines[0].fragments
        #expect(fragments.map(\.text) == ["S", "C", "O", "R", "E", "n", "o", "w"])
        #expect(abs(fragments[1].x - 10.8) < 1e-9)
        #expect(abs(fragments[5].x - 64.8) < 1e-9)
    }

    @Test
    func oneLine() {
        let text = layout("Ben owes")
        #expect(text.lines.count == 1)
        #expect(text.size == CGSize(width: 80, height: 18))
        #expect(text.firstBaseline == 12)
        #expect(text.lastBaseline == 12)
    }

    @Test
    func wrapsAtWordsAndSizesByTheSpaceItWrappedAt() {
        // "Ben owes " is 90 wide with its space, 80 without: it fits 85. The oracle
        // (handoff/cases/style-probe.md): a wrapped line's width counts the whitespace it was wrapped
        // at, though it is not drawn; never past the width offered.
        let text = layout("Ben owes Ana", width: 85)
        #expect(text.lines.map(\.width) == [80, 30])
        #expect(text.lines.map(\.trailingSpace) == [5, 0])
        #expect(text.size == CGSize(width: 85, height: 36))
        #expect(layout("Ben owes Ana", width: 95).size.width == 90)
        #expect(text.lastBaseline == 30)
    }

    /// A word wider than a line starts a line of its own and is cut between characters, as CoreText
    /// wraps it by word.
    @Test
    func aWordWiderThanTheLineIsCutOnLinesOfItsOwn() {
        let text = layout("a settlement", width: 50)
        #expect(text.lines.map(\.width) == [10, 50, 50])
        #expect(text.lines.map { $0.fragments.map(\.text).joined() } == ["a", "settl", "ement"])
        // A word that fits a line keeps wrapping whole.
        #expect(layout("ab cdefg", width: 50).lines.map(\.width) == [20, 50])
    }

    @Test
    func newlineEndsTheLine() {
        #expect(layout("Ana\nBen", width: 1000).lines.map(\.width) == [30, 30])
        // A server's lines end in two characters, which Swift takes for one.
        #expect(layout("Ana\r\nBen", width: 1000).lines.map(\.width) == [30, 30])
        #expect(layout("Ana\u{2028}Ben", width: 1000).lines.map(\.width) == [30, 30])
    }

    @Test
    func lineLimitDropsLinesAndEndsInAnEllipsis() {
        let text = layout("one two three", width: 40, lineLimit: 2)
        #expect(text.lines.map(\.width) == [30, 40])
        #expect(text.lines[1].fragments.map(\.text) == ["two", "\u{2026}"])
        #expect(text.isTruncated)
        #expect(!layout("one two", width: 40, lineLimit: 2).isTruncated)
    }

    /// Lines past the height offered are cut, one line kept at least, and the text that followed is cut
    /// by character where it and the ellipsis fit (the oracle's CoreDataProbe memo: "… 1 in its…").
    @Test
    func heightCutsLinesAndTheTailByCharacter() {
        let text = layout("ab cdefgh", width: 50, height: 20)
        #expect(text.isTruncated)
        #expect(text.lines.count == 1)
        #expect(text.lines[0].fragments.map(\.text) == ["ab", "c", "\u{2026}"])
        #expect(text.size == CGSize(width: 50, height: 18))
        #expect(layout("ab cdefgh", width: 50, height: 0).lines.count == 1)
        // "cdefgh" is wider than a line: "ab", "cdefg", "h" need three lines.
        #expect(layout("ab cdefgh", width: 50, height: 36).isTruncated)
        #expect(!layout("ab cdefgh", width: 50, height: 54).isTruncated)
    }
}
#endif
