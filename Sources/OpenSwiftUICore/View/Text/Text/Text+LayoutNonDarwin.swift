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
/// What it does not do yet: break inside a word that is wider than a line (it overflows), kern across
/// runs, bidirectional reordering, hyphenation, and truncation marks (a line limit drops lines).
package struct NonDarwinTextLayout {
    /// A word set in its run's font and attributes, at `x` from the start of its line.
    package struct Fragment {
        package var x: CGFloat
        package var text: String
        package var font: CTFont
        package var attributes: [NSAttributedString.Key: Any]
    }

    package struct Line {
        package var width: CGFloat = 0
        package var ascent: CGFloat = 0
        package var descent: CGFloat = 0
        package var leading: CGFloat = 0
        package var fragments: [Fragment] = []
        /// The whitespace the line was wrapped at, after its last word: not drawn, but part of the line's
        /// typographic width, which sizes the text (as CoreText's line bounds count trailing whitespace).
        package var trailingSpace: CGFloat = 0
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

        /// Shaped by the font's face (``PlatformFontFace``).
        package static let font = Measure(
            advance: { font, text in font.advance(of: text) },
            line: { font in (font.ascent, font.descent, font.leading) }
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

    /// The default font of a run that names none: the body text style.
    package static let defaultFont: CTFont = {
        let metrics = Font.TextStyle.body.nonDarwinMetrics(.large)
        return CTFont(descriptor: CTFontDescriptor(pointSize: metrics.pointSize, weight: metrics.weight))
    }()

    package init(
        _ string: NSAttributedString,
        width maxWidth: CGFloat,
        lineLimit: Int?,
        measure: Measure = .font
    ) {
        var lines = Self.breakLines(string, width: maxWidth, measure: measure)
        // A last line of one word is not left alone: the word before it comes down with it, as
        // long as the lines before stay as they were (the oracle's ContentUnavailableView.search
        // description in 261⅓ points: "Check the spelling or try a" / "new search.").
        if lines.count >= 2, Self.isOrphan(lines[lines.count - 1]), lines[lines.count - 2].fragments.count >= 2 {
            let narrower = Self.breakLines(string, width: lines[lines.count - 2].width - 0.01, measure: measure)
            if narrower.count == lines.count,
               !Self.isOrphan(narrower[narrower.count - 1]),
               zip(lines.dropLast(2), narrower.dropLast(2)).allSatisfy({ $0.fragments.count == $1.fragments.count }) {
                lines = narrower
            }
        }
        let isTruncated = lineLimit.map { $0 > 0 && lines.count > $0 } ?? false
        if isTruncated, let lineLimit {
            lines.removeLast(lines.count - lineLimit)
        }
        self.lines = lines
        self.isTruncated = isTruncated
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
        func include(_ font: CTFont, shift: CGFloat = 0) {
            let metrics = measure.line(font)
            line.ascent = max(line.ascent, metrics.ascent + max(0, shift))
            line.descent = max(line.descent, metrics.descent + max(0, -shift))
            line.leading = max(line.leading, metrics.leading)
        }

        string.enumerateAttributes(
            in: NSRange(location: 0, length: string.length),
            options: []
        ) { attributes, range, _ in
            let font = (attributes[.kitFont] as? CTFont) ?? Self.defaultFont
            let tracking = (attributes[.kitTracking] as? CGFloat) ?? 0
            let shift = (attributes[.kitBaselineOffset] as? CGFloat) ?? 0
            let charWrapping = (attributes[.kitParagraphStyle] as? NSParagraphStyle)?.lineBreakMode == .byCharWrapping
            /// The advance of `text` with its tracking.
            func advance(_ text: Substring) -> CGFloat {
                measure.advance(font, text) + tracking * CGFloat(text.count)
            }
            let run = text.substring(with: range)
            include(font, shift: shift)
            // Words with the whitespace that follows them; a newline ends the line.
            var rest = Substring(run)
            while !rest.isEmpty {
                if rest.first == "\n" {
                    close()
                    include(font, shift: shift)
                    rest = rest.dropFirst()
                    continue
                }
                let wordEnd = rest.firstIndex { $0 == " " || $0 == "\n" } ?? rest.endIndex
                var word = rest[rest.startIndex ..< wordEnd]
                let spaceEnd = rest[wordEnd...].firstIndex { $0 != " " } ?? rest.endIndex
                let space = rest[wordEnd ..< spaceEnd]
                rest = rest[spaceEnd...]

                // Wrapping by character (redacted text): a word that does not fit is cut where the
                // line ends, and the rest goes on the next lines.
                while charWrapping, !word.isEmpty,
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
                            include(font, shift: shift)
                            continue
                        }
                        fitted = word.index(after: word.startIndex)
                    }
                    let piece = word[word.startIndex ..< fitted]
                    let x = lineHasContent ? line.width + pendingSpace : 0
                    line.fragments.append(Fragment(x: x, text: String(piece), font: font, attributes: attributes))
                    line.width = x + advance(piece)
                    lineHasContent = true
                    pendingSpace = 0
                    word = word[fitted...]
                    close()
                    include(font, shift: shift)
                }
                let wordWidth = advance(word)
                if lineHasContent && line.width + pendingSpace + wordWidth > maxWidth {
                    // Up to the width offered: a wrapped line asks for no more than it was given.
                    line.trailingSpace = max(0, min(pendingSpace, maxWidth - line.width))
                    close()
                    include(font, shift: shift)
                }
                let x = line.width + pendingSpace
                if !word.isEmpty {
                    // One fragment per word, where it was measured: spaces are the gaps between them.
                    if tracking == 0 {
                        line.fragments.append(Fragment(x: x, text: String(word), font: font, attributes: attributes))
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
                                attributes: attributes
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
        lines.append(line)
        return lines
    }
}
#endif
