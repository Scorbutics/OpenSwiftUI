//
//  Text+LayoutNonDarwin.swift
//  OpenSwiftUICore
//
//  Status: Non-Darwin only. On Apple platforms `boundingRect(with:options:context:)` lays text out.

#if !(canImport(CoreText) && canImport(Darwin))
package import Foundation

/// Text laid out into lines without CoreText: each run is shaped in its own font (``CTFont`` /
/// ``PlatformFontFace``), and words are wrapped greedily at the proposed width.
///
/// Tracking (`.tracking`, `kitTracking`) adds its points after every character cluster, the last one
/// included ("SCORE" tracked 0.8 is 4 pt wider on iOS); a word stays shaped whole (its kerning kept),
/// and a tracked word is set one cluster a fragment, each where tracking puts it.
///
/// `kerning` is spaced as tracking is, where there is none (motu's Bullseye, run 52525879179: a footnote kerned 2 in
/// bold).
///
/// Text that runs out of lines (its line limit) or of height (the height offered) keeps the lines that
/// fit, at least one, and its last line ends in "…" where the text that followed is cut, character by
/// character, as CoreText truncates a tail (the oracle's CoreDataProbe: a memo offered 365 points and one
/// line's height is "… 1 in its…", 364.67 wide).
///
/// An image in the text (`Text(Image(…))`) is a letter as wide as it is, on its own baseline; its line is as tall as
/// it when it is the taller (the oracle, motu's recording of Wordle-Like, run 51877071269: at 28 points bold a
/// question mark in a circle is a 33⅔-point line, a gear 35).
///
/// A word wider than a whole line is cut between characters on lines of its own, as CoreText wraps
/// it. What it does not do yet: kern across runs and hyphenation.
///
/// Words written from the right are set from the right, a word at a time (``reordered(_:)``): letters and digits
/// mixed in one word are the shaper's.
package struct NonDarwinTextLayout {
    /// A word set in its run's font and attributes, at `x` from the start of its line.
    package struct Fragment {
        package var x: CGFloat
        package var text: String
        package var font: CTFont
        package var attributes: [NSAttributedString.Key: Any]
        /// Where its text starts in the string, in UTF-16 units.
        package var location: Int = 0
        package var width: CGFloat = 0
        var attachment: OpenSwiftUITextAttachment? { attributes[.kitAttachment] as? OpenSwiftUITextAttachment }
    }

    package struct Line {
        package var width: CGFloat = 0
        package var ascent: CGFloat = 0
        package var descent: CGFloat = 0
        package var leading: CGFloat = 0
        package var fragments: [Fragment] = []
        /// How wide each of them is.
        fileprivate var widths: [CGFloat] { fragments.map(\.width) }
        /// The whitespace the line was wrapped at, after its last word: not drawn, but part of the line's
        /// typographic width, which sizes the text (as CoreText's line bounds count trailing whitespace).
        package var trailingSpace: CGFloat = 0
        /// What is between this line and the next: its fonts' leading and the paragraph's line spacing. Counted in
        /// `leading` where a line follows.
        package var gap: CGFloat = 0
        package var height: CGFloat { ascent + descent + leading }
    }

    /// How a run's text and lines are measured: by its font, or by fixed rules in tests.
    package struct Measure {
        package var advance: (CTFont, Substring) -> CGFloat
        package var line: (CTFont) -> (ascent: CGFloat, descent: CGFloat, leading: CGFloat)

        package init(
            advance: @escaping (CTFont, Substring) -> CGFloat,
            line: @escaping (CTFont) -> (ascent: CGFloat, descent: CGFloat, leading: CGFloat)
        ) {
            self.advance = advance
            self.line = line
        }

        /// Shaped by the font's face (``PlatformFontFace``). The line gap a font declares is left out, of one line and
        /// between lines (the oracle, motu's recording of Wiggles, run 51362919095: a font with a gap of a quarter
        /// of its size has a 24-point line at 24, and ten lines at 16 are 160 high); it counts between texts only.
        package static let font = Measure(
            advance: { font, text in font.advance(of: text) },
            line: { font in (font.ascent, font.descent, 0) }
        )
    }

    package var lines: [Line]
    /// Lines were dropped to keep to the line limit.
    package var isTruncated = false

    package var size: CGSize {
        CGSize(
            width: lines.map { $0.width + $0.trailingSpace }.max() ?? 0,
            height: lines.reduce(0) { $0 + $1.height }
        )
    }

    /// From the top of the text to the first line's baseline.
    package var firstBaseline: CGFloat { lines.first?.ascent ?? 0 }

    /// From the top of the text to the last line's baseline.
    package var lastBaseline: CGFloat {
        guard let last = lines.last else { return 0 }
        return size.height - last.descent - last.leading
    }

    /// What follows a tab starts at the next multiple of this from the line's start (`NSParagraphStyle`'s default stops;
    /// motu's recording of StrikeOut, run 51936490132: "Snooze Time:\t 5 min" goes on at 112 points).
    private static let tabInterval: CGFloat = 28

    /// The default font of a run that names none: the body text style.
    package static let defaultFont: CTFont = {
        let metrics = Font.TextStyle.body.nonDarwinMetrics(.large)
        return CTFont(descriptor: CTFontDescriptor(pointSize: metrics.pointSize, weight: metrics.weight))
    }()

    package init(
        _ string: NSAttributedString,
        width maxWidth: CGFloat,
        lineLimit: Int?,
        height maxHeight: CGFloat = .infinity,
        measure: Measure = .font
    ) {
        var lines = Self.breakLines(string, width: maxWidth, measure: measure)
        // A last line of one word is not left alone: the word before it comes down with it, as
        // long as the lines before stay as they were (the oracle's ContentUnavailableView.search
        // description in 261⅓ points: "Check the spelling or try a" / "new search.").
        if lines.count >= 2, Self.isOrphan(lines[lines.count - 1]), Self.startsAWord(lines[lines.count - 1], of: string), lines[lines.count - 2].fragments.count >= 2 {
            let narrower = Self.breakLines(string, width: lines[lines.count - 2].width - 0.01, measure: measure)
            if narrower.count == lines.count,
               !Self.isOrphan(narrower[narrower.count - 1]),
               zip(lines.dropLast(2), narrower.dropLast(2)).allSatisfy({ $0.fragments.count == $1.fragments.count }) {
                lines = narrower
            }
        }
        var kept = lines.count
        if let lineLimit, lineLimit > 0 {
            kept = min(kept, lineLimit)
        }
        // The lines whose bottom is within the height, one at least.
        if maxHeight.isFinite {
            var bottom: CGFloat = 0
            var fitting = 0
            for (index, line) in lines.prefix(kept).enumerated() {
                bottom += line.height + (index > 0 ? lines[index - 1].gap : 0)
                guard bottom <= maxHeight + 0.001 else { break }
                fitting += 1
            }
            kept = min(kept, max(fitting, 1))
        }
        let isTruncated = kept < lines.count
        if isTruncated {
            let last = lines[kept - 1]
            lines.removeLast(lines.count - kept + 1)
            lines.append(Self.truncatedTail(last, in: string, width: maxWidth, measure: measure))
        }
        for index in lines.indices.dropLast() {
            lines[index].leading += lines[index].gap
        }
        self.lines = lines.map(Self.reordered)
        self.isTruncated = isTruncated
    }

    /// `line` with the text after it run on, cut where it and an ellipsis fit in `maxWidth`, the
    /// ellipsis in the font of the text before it.
    private static func truncatedTail(_ line: Line, in string: NSAttributedString, width maxWidth: CGFloat, measure: Measure) -> Line {
        guard let start = line.fragments.first?.location, start < string.length else { return line }
        let rest = string.attributedSubstring(from: NSRange(location: start, length: string.length - start))
        let paragraph = string.attribute(.kitParagraphStyle, at: start, effectiveRange: nil) as? NSParagraphStyle
        if let mode = paragraph?.lineBreakMode, mode == .byTruncatingMiddle || mode == .byTruncatingHead,
           let cut = truncatedBefore(line, rest, isMiddle: mode == .byTruncatingMiddle, start: start, width: maxWidth, measure: measure) {
            return cut
        }
        guard let runOn = breakLines(rest, width: .greatestFiniteMagnitude, measure: measure).first,
              let first = runOn.fragments.first else { return line }
        func advance(_ fragment: Fragment, _ text: Substring) -> CGFloat {
            (fragment.attachment?.graphicsImage.size.width ?? measure.advance(fragment.font, text)) + Self.tracking(fragment.attributes) * CGFloat(text.count)
        }
        var truncated = line
        truncated.fragments = []
        truncated.trailingSpace = 0
        var end: CGFloat = 0
        var style = first
        for fragment in runOn.fragments {
            let ellipsis = advance(fragment, "\u{2026}")
            let whole = Substring(fragment.text)
            if fragment.x + advance(fragment, whole) + ellipsis <= maxWidth {
                truncated.fragments.append(fragment)
                end = fragment.x + advance(fragment, whole)
                style = fragment
                continue
            }
            var cut = whole.startIndex
            while cut < whole.endIndex {
                let next = whole.index(after: cut)
                guard fragment.x + advance(fragment, whole[..<next]) + ellipsis <= maxWidth else { break }
                cut = next
            }
            if cut > whole.startIndex {
                var piece = fragment
                piece.text = String(whole[..<cut])
                piece.width = advance(fragment, whole[..<cut])
                truncated.fragments.append(piece)
                end = fragment.x + advance(fragment, whole[..<cut])
                style = fragment
            }
            break
        }
        truncated.fragments.append(Fragment(x: end, text: "\u{2026}", font: style.font, attributes: style.attributes, width: advance(style, "\u{2026}")))
        truncated.width = end + advance(style, "\u{2026}")
        return truncated
    }

    /// `line` cut before its text's end: at its head, or where as much of it is before the ellipsis as after it ("American
    /// Ex…al Gold Card", motu's Twenty, ios-apps run 52254263390).
    private static func truncatedBefore(_ line: Line, _ rest: NSAttributedString, isMiddle: Bool, start: Int, width maxWidth: CGFloat, measure: Measure) -> Line? {
        let paragraph = (rest.string as NSString).rangeOfCharacter(from: .newlines).location
        let whole = paragraph == NSNotFound ? rest : rest.attributedSubstring(from: NSRange(location: 0, length: paragraph))
        let text = whole.string, ends = text.indices.map { $0.utf16Offset(in: text) } + [whole.length]
        guard ends.count > 1 else { return nil }
        /// The line that keeps `count` of its characters.
        func cut(_ count: Int) -> Line? {
            let before = isMiddle ? (count + 1) / 2 : 0, after = count - before
            let result = NSMutableAttributedString(attributedString: whole.attributedSubstring(from: NSRange(location: 0, length: ends[before])))
            let from = ends[ends.count - 1 - after]
            result.append(NSAttributedString(string: "\u{2026}", attributes: whole.attributes(at: min(max(ends[before] - 1, 0), whole.length - 1), effectiveRange: nil)))
            result.append(whole.attributedSubstring(from: NSRange(location: from, length: whole.length - from)))
            guard var made = breakLines(result, width: .greatestFiniteMagnitude, measure: measure).first, made.width <= maxWidth else { return nil }
            for index in made.fragments.indices {
                let location = made.fragments[index].location
                made.fragments[index].location = start + (location <= ends[before] ? location : location - ends[before] - 1 + from)
            }
            return made
        }
        // The most characters that fit.
        var fits = 0, tooMany = ends.count - 1
        guard var made = cut(0) else { return nil }
        while tooMany - fits > 1 {
            let count = (fits + tooMany) / 2
            if let wider = cut(count) { fits = count; made = wider } else { tooMany = count }
        }
        made.gap = line.gap
        return made
    }

    /// The line begins where a word does, not in the middle of one.
    private static func startsAWord(_ line: Line, of string: NSAttributedString) -> Bool {
        guard let location = line.fragments.first?.location, location > 0 else { return true }
        let before = (string.string as NSString).character(at: location - 1)
        return before == 0x20 || before == 0x09 || before == 0x0A
    }

    private static func tracking(_ attributes: [NSAttributedString.Key: Any]) -> CGFloat {
        (attributes[.kitTracking] as? CGFloat) ?? (attributes[.kitKern] as? CGFloat) ?? 0
    }

    /// Where a line may end within a word: after a hyphen or a slash that letters follow ("…-A088-" / "A778…", "https://" /
    /// "example.org/a/" / "long/path", "arcgis.com/" / "0MSE…": motu's recordings of Factory and Twenty, ios-apps run 52254263390, and of
    /// CoronaVirusTrackerSwiftUI).
    private static func breakWithin(_ word: Substring) -> String.Index? {
        guard word.utf8.contains(where: { $0 == 0x2D || $0 == 0x2F }) else { return nil }
        var index = word.startIndex
        while let next = word.index(index, offsetBy: 1, limitedBy: word.endIndex), next < word.endIndex {
            // Nor in a number: "12/28".
            let isAfterNumber = index > word.startIndex && word[word.index(before: index)].isNumber
            if word[index] == "/", word[next].isLetter || (word[next].isNumber && !isAfterNumber) { return next }
            if word[index] == "-", index > word.startIndex, word[next].isLetter { return next }
            index = next
        }
        return nil
    }

    /// Chinese and Japanese signs, kana and their marks (Korean is written with spaces).
    private static func isIdeographic(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x2E80 ... 0x30FF, 0x31A0 ... 0x4DBF, 0x4E00 ... 0x9FFF, 0xF900 ... 0xFAFF, 0xFF01 ... 0xFF60, 0x20000 ... 0x3FFFF: true
        default: false
        }
    }

    /// What begins no line, and what ends none (the non-starters, closing and opening marks of Unicode's line breaking, UAX 14).
    private static let beginsNoLine = Set("、。，．！？；：）」』】〕〉》〗〙〛”’…‥ー々〻ゝゞヽヾ・゠〜)]},.!?:;%％ぁぃぅぇぉっゃゅょゎァィゥェォッャュョヮヵヶ")
    private static let endsNoLine = Set("（「『【〔〈《〖〘〚“‘([{＄￥$¥£#")

    /// The last place beside an ideograph where a line may end, and for which `fits` holds.
    private static func lastBreak(in word: Substring, where fits: (String.Index) -> Bool) -> String.Index? {
        var last: String.Index?
        var index = word.startIndex
        while let next = word.index(index, offsetBy: 1, limitedBy: word.endIndex), next < word.endIndex {
            let before = word[index], after = word[next]
            if before.unicodeScalars.contains(where: isIdeographic) || after.unicodeScalars.contains(where: isIdeographic),
               !endsNoLine.contains(before), !beginsNoLine.contains(after) {
                guard fits(next) else { break }
                last = next
            }
            index = next
        }
        return last
    }

    /// Which way a word is written: by its first letter, or none of its own (punctuation, symbols). A number runs from
    /// the left, and sits as its neighbours do.
    private enum Direction { case left, right, number, none }

    private static func direction(of text: String) -> Direction {
        var isNumber = false
        for scalar in text.unicodeScalars {
            if isWrittenFromTheRight(scalar) { return .right }
            if scalar.properties.isAlphabetic { return .left }
            if scalar.properties.numericType != nil { isNumber = true }
        }
        return isNumber ? .number : .none
    }

    /// Hebrew, Arabic and the scripts beside them, with their presentation forms; not their digits.
    package static func isWrittenFromTheRight(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x0660 ... 0x0669, 0x06F0 ... 0x06F9: false
        case 0x0590 ... 0x08FF, 0x200F, 0xFB1D ... 0xFDFF, 0xFE70 ... 0xFEFC, 0x10800 ... 0x10FFF, 0x1E800 ... 0x1EFFF: true
        default: false
        }
    }

    /// `line` with its words where they are read from: the line runs the way of its first letter, whatever the layout's
    /// direction (the oracle's ExpandableText, run 52689017566: Latin words in a right-to-left layout end in "…" at
    /// the right; Portefeuille's Persian, run 53080463807), and words of the other way keep their own order in it.
    private static func reordered(_ line: Line) -> Line {
        let own = line.fragments.map { direction(of: $0.text) }
        guard own.contains(.right) else { return line }
        let isFromRight = own.first { $0 == .left || $0 == .right } == .right
        let base = isFromRight ? 1 : 0
        // Each word's level: odd from the right.
        func strong(_ range: some Sequence<Int>) -> Int? {
            range.lazy.compactMap { own[$0] == .left ? 0 : own[$0] == .right || own[$0] == .number && isNumberFromRight($0) ? 1 : nil }.first
        }
        func isNumberFromRight(_ index: Int) -> Bool {
            (own[..<index].last { $0 == .left || $0 == .right } ?? (isFromRight ? .right : .left)) == .right
        }
        func side(_ index: Int) -> Int {
            switch own[index] {
            case .left: return 0
            case .right: return 1
            case .number: return isNumberFromRight(index) ? 1 : 0
            case .none:
                let before = strong(stride(from: index - 1, through: 0, by: -1)) ?? base
                let after = strong(own.indices[(index + 1)...]) ?? base
                return before == after ? before : base
            }
        }
        let sides = own.indices.map(side)
        // Runs of one side; those of the other side than the line's are turned within themselves.
        let fragments = line.fragments
        /// Where a word's room ends: where the next begins, its spaces left out of the count.
        func gap(after index: Int) -> CGFloat {
            index + 1 < fragments.count ? fragments[index + 1].x - fragments[index].x - widths[index] : 0
        }
        let widths = line.widths
        var order: [Int] = [], start = 0
        while start < sides.count {
            var end = start + 1
            while end < sides.count, sides[end] == sides[start] { end += 1 }
            order += sides[start] == base ? Array(start ..< end) : (start ..< end).reversed()
            start = end
        }
        // Laid one after the other the line's way, with the gap the two had that are neighbours in the text.
        var result = line
        var x: CGFloat = isFromRight ? line.width : fragments[0].x
        for (place, index) in order.enumerated() {
            if place > 0 {
                let space = gap(after: max(0, min(index, order[place - 1])))
                x += isFromRight ? -space : space
            }
            if isFromRight { x -= widths[index] }
            result.fragments[index].x = x
            if !isFromRight { x += widths[index] }
        }
        return result
    }

    /// One word, from one run, on its line.
    private static func isOrphan(_ line: Line) -> Bool {
        line.fragments.count == 1 && !(line.fragments[0].text.contains(" "))
    }

    /// The string's lines, each word on the first line it fits in `maxWidth`.
    private static func breakLines(_ string: NSAttributedString, width maxWidth: CGFloat, measure: Measure) -> [Line] {
        var lines: [Line] = []
        var line = Line()
        var lineHasContent = false
        /// Trailing whitespace of the line so far: it counts only once something follows it.
        var pendingSpace: CGFloat = 0
        let text = string.string as NSString

        func close() {
            lines.append(line)
            line = Line()
            lineHasContent = false
            pendingSpace = 0
        }
        /// A run raised by `shift` (its baseline offset) reaches that much higher; lowered, lower
        /// (as CoreText sets it: the oracle's `baselineOffset(8)` text is 8 points taller, its glyphs
        /// where they were from its top).
        func include(_ font: CTFont, shift: CGFloat = 0, spacing: CGFloat = 0, holding attachment: OpenSwiftUITextAttachment? = nil) {
            let metrics = measure.line(font)
            // Asked for, the spacing is in place of the style's own, where it is more (motu's Fourteenths, ios-apps run
            // 53202176428: three lines of a footnote 4 apart are 54.67 high).
            let gap = max(font.descriptor.styleLeading, spacing)
            line.gap = line.ascent == 0 ? gap : max(line.gap, gap)
            line.ascent = max(line.ascent, metrics.ascent + max(0, shift))
            line.descent = max(line.descent, metrics.descent + max(0, -shift))
            line.leading = max(line.leading, metrics.leading)
            if let attachment {
                line.ascent = max(line.ascent, attachment.graphicsImage.size.height - attachment.descent + shift)
                line.descent = max(line.descent, attachment.descent - shift)
            }
        }

        string.enumerateAttributes(
            in: NSRange(location: 0, length: string.length),
            options: []
        ) { attributes, range, _ in
            let font = (attributes[.kitFont] as? CTFont) ?? Self.defaultFont
            let tracking = Self.tracking(attributes)
            let shift = (attributes[.kitBaselineOffset] as? CGFloat) ?? 0
            let paragraph = attributes[.kitParagraphStyle] as? NSParagraphStyle
            let charWrapping = paragraph?.lineBreakMode == .byCharWrapping
            let spacing = paragraph?.lineSpacing ?? 0
            /// The advance of `text` with its tracking.
            let attachment = attributes[.kitAttachment] as? OpenSwiftUITextAttachment
            func advance(_ text: Substring) -> CGFloat {
                (text.isEmpty ? 0 : attachment?.graphicsImage.size.width ?? measure.advance(font, text)) + tracking * CGFloat(text.count)
            }
            let run = text.substring(with: range)
            /// Where `index` of the run is in the string, in UTF-16 units.
            func location(_ index: String.Index) -> Int {
                range.location + run.utf16.distance(from: run.startIndex, to: index)
            }
            include(font, shift: shift, spacing: spacing)
            // Words with the whitespace that follows them; a newline ends the line.
            var rest = Substring(run)
            while !rest.isEmpty {
                // ("\r\n" is one character, and ends one line.)
                if let first = rest.first, first.isNewline {
                    close()
                    include(font, shift: shift, spacing: spacing)
                    rest = rest.dropFirst()
                    continue
                }
                if rest.first == "\t" {
                    let x = line.width + pendingSpace
                    pendingSpace = ((x / Self.tabInterval).rounded(.down) + 1) * Self.tabInterval - line.width
                    lineHasContent = true
                    rest = rest.dropFirst()
                    continue
                }
                var wordEnd = rest.firstIndex { $0 == " " || $0.isNewline || $0 == "\t" } ?? rest.endIndex
                if attachment == nil, tracking == 0, let part = Self.breakWithin(rest[..<wordEnd]) { wordEnd = part }
                var word = rest[rest.startIndex ..< wordEnd]
                let spaceEnd = rest[wordEnd...].firstIndex { $0 != " " } ?? rest.endIndex
                var space = rest[wordEnd ..< spaceEnd]
                // Written without spaces: the line ends after the last sign of it that fits, and its marks stay with what they
                // are beside (Exporter's Chinese, ios-apps-26 run 53273717246).
                if !charWrapping, attachment == nil, tracking == 0, word.unicodeScalars.contains(where: Self.isIdeographic) {
                    let available = maxWidth - (lineHasContent ? line.width + pendingSpace : 0)
                    if advance(word) > available {
                        if let end = Self.lastBreak(in: word, where: { advance(word[..<$0]) <= available }) {
                            space = rest[end ..< end]
                            rest = rest[end...]
                            word = word[..<end]
                        } else if lineHasContent {
                            line.trailingSpace = max(0, min(pendingSpace, maxWidth - line.width))
                            close()
                            include(font, shift: shift, spacing: spacing)
                            continue
                        } else { rest = rest[spaceEnd...] }
                    } else { rest = rest[spaceEnd...] }
                } else { rest = rest[spaceEnd...] }

                // Wrapping by word, a word wider than a whole line starts a line of its own and is cut
                // between characters there, as CoreText cuts it.
                let tooWide = !charWrapping && advance(word) > maxWidth
                if tooWide, lineHasContent {
                    line.trailingSpace = max(0, min(pendingSpace, maxWidth - line.width))
                    close()
                    include(font, shift: shift, spacing: spacing)
                }
                // Wrapping by character (redacted text), or a word wider than a line: a word that does
                // not fit is cut where the line ends, and the rest goes on the next lines.
                while charWrapping || tooWide, !word.isEmpty,
                      advance(word) > maxWidth - (lineHasContent ? line.width + pendingSpace : 0) {
                    let available = maxWidth - (lineHasContent ? line.width + pendingSpace : 0)
                    var fitted = word.startIndex
                    while fitted < word.endIndex {
                        let next = word.index(after: fitted)
                        guard advance(word[word.startIndex ..< next]) <= available else { break }
                        fitted = next
                    }
                    if fitted == word.startIndex {
                        if lineHasContent {
                            close()
                            include(font, shift: shift, spacing: spacing)
                            continue
                        }
                        fitted = word.index(after: word.startIndex)
                    }
                    let piece = word[word.startIndex ..< fitted]
                    let x = lineHasContent ? line.width + pendingSpace : 0
                    line.fragments.append(Fragment(x: x, text: String(piece), font: font, attributes: attributes, location: location(piece.startIndex), width: advance(piece)))
                    line.width = x + advance(piece)
                    lineHasContent = true
                    pendingSpace = 0
                    word = word[fitted...]
                    // Its last character ends the word, not the line: nothing is on the next one yet.
                    if word.isEmpty { break }
                    // A word cut before its last character has no style's leading there: "168,935" as 168,93 and 5 is
                    // 40⅔ tall in CoronaVirusTracker's recording (run 51463261083), "5,961,143" as 5,961,1 and 43 is 42⅓.
                    if tooWide, word.count == 1 { line.gap = spacing }
                    close()
                    include(font, shift: shift, spacing: spacing)
                }
                let wordWidth = advance(word)
                if !word.isEmpty, lineHasContent && line.width + pendingSpace + wordWidth > maxWidth {
                    // Up to the width offered: a wrapped line asks for no more than it was given.
                    line.trailingSpace = max(0, min(pendingSpace, maxWidth - line.width))
                    close()
                    include(font, shift: shift, spacing: spacing)
                }
                let x = line.width + pendingSpace
                if !word.isEmpty {
                    if let attachment { include(font, shift: shift, spacing: spacing, holding: attachment) }
                    // One fragment per word, where it was measured: spaces are the gaps between them.
                    if tracking == 0 || attachment != nil {
                        line.fragments.append(Fragment(x: x, text: String(word), font: font, attributes: attributes, location: location(word.startIndex), width: wordWidth))
                    } else {
                        // Each cluster where the word, shaped whole, puts it, moved by the tracking before it.
                        var index = word.startIndex
                        var count: CGFloat = 0
                        while index < word.endIndex {
                            let next = word.index(after: index)
                            let before = measure.advance(font, word[word.startIndex ..< index])
                            line.fragments.append(Fragment(
                                x: x + before + tracking * count,
                                text: String(word[index ..< next]),
                                font: font,
                                attributes: attributes,
                                location: location(index),
                                width: measure.advance(font, word[word.startIndex ..< next]) - before + tracking
                            ))
                            index = next
                            count += 1
                        }
                    }
                }
                line.width = x + wordWidth
                lineHasContent = true
                pendingSpace = advance(space)
            }
        }
        // A text's own last spaces count too: SwiftUIWebSockets' "Connect " is 69 wide on iOS (motu's run 52525879179).
        if lineHasContent { line.trailingSpace = max(0, min(pendingSpace, maxWidth - line.width)) }
        lines.append(line)
        return lines
    }
}
#endif
