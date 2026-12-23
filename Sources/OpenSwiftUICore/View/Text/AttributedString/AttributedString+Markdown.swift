//
//  AttributedString+Markdown.swift
//  OpenSwiftUICore
//
//  Status: OpenSwiftUI addition for platforms whose Foundation reads no Markdown

#if !canImport(Darwin)
public import Foundation
import UIFoundation_Private

extension AttributedString {
    /// Options that affect the parsing of Markdown content into an attributed string.
    public struct MarkdownParsingOptions: Sendable {
        public enum InterpretedSyntax: Sendable {
            case full
            case inlineOnly
            case inlineOnlyPreservingWhitespace
        }

        public enum FailurePolicy: Sendable {
            case throwError
            case returnPartiallyParsedIfPossible
        }

        public var allowsExtendedAttributes: Bool

        public var interpretedSyntax: InterpretedSyntax

        public var failurePolicy: FailurePolicy

        public var languageCode: String?

        public init(
            allowsExtendedAttributes: Bool = false,
            interpretedSyntax: InterpretedSyntax = .full,
            failurePolicy: FailurePolicy = .throwError,
            languageCode: String? = nil
        ) {
            self.allowsExtendedAttributes = allowsExtendedAttributes
            self.interpretedSyntax = interpretedSyntax
            self.failurePolicy = failurePolicy
            self.languageCode = languageCode
        }
    }

    /// Creates an attributed string from a Markdown-formatted string.
    ///
    /// Only the inline syntax is read here (emphasis, strong emphasis, code,
    /// strikethrough, links and escapes): the marks of a block, such as a
    /// heading's, stay in the text.
    public init(
        markdown: String,
        options: MarkdownParsingOptions = .init(),
        baseURL: URL? = nil
    ) throws {
        self = InlineMarkdown(text: Array(markdown), baseURL: baseURL).attributedString
    }

    /// Creates an attributed string from Markdown-formatted data.
    public init(
        markdown: Data,
        options: MarkdownParsingOptions = .init(),
        baseURL: URL? = nil
    ) throws {
        try self.init(
            markdown: String(decoding: markdown, as: UTF8.self),
            options: options,
            baseURL: baseURL
        )
    }
}

// MARK: - InlineMarkdown

/// CommonMark's inline syntax, and GitHub's strikethrough.
private struct InlineMarkdown {
    let text: [Character]

    let baseURL: URL?

    private static let delimiters: [(mark: String, intent: InlinePresentationIntent)] = [
        ("***", [.stronglyEmphasized, .emphasized]),
        ("___", [.stronglyEmphasized, .emphasized]),
        ("**", .stronglyEmphasized),
        ("__", .stronglyEmphasized),
        ("~~", .strikethrough),
        ("*", .emphasized),
        ("_", .emphasized),
    ]

    var attributedString: AttributedString {
        parse(0 ..< text.count, intent: [])
    }

    private func parse(_ range: Range<Int>, intent: InlinePresentationIntent) -> AttributedString {
        var result = AttributedString()
        var plain = ""
        var index = range.lowerBound

        func append(_ string: String, _ intent: InlinePresentationIntent) {
            guard !string.isEmpty else { return }
            var run = AttributedString(string)
            if !intent.isEmpty {
                run.inlinePresentationIntent = intent
            }
            result += run
        }
        func flush() {
            append(plain, intent)
            plain = ""
        }

        while index < range.upperBound {
            let character = text[index]
            if character == "\\", index + 1 < range.upperBound, isPunctuation(text[index + 1]) {
                plain.append(text[index + 1])
                index += 2
                continue
            }
            if character == "`" {
                let count = text[index ..< range.upperBound].prefix { $0 == "`" }.count
                let start = index + count
                if let end = closingCode(count, in: start ..< range.upperBound) {
                    flush()
                    append(String(text[start ..< end]), intent.union(.code))
                    index = end + count
                } else {
                    plain.append(String(repeating: "`", count: count))
                    index = start
                }
                continue
            }
            if character == "[", let link = link(at: index, in: range) {
                flush()
                var label = parse(link.label, intent: intent)
                label.link = link.url
                result += label
                index = link.end
                continue
            }
            if let run = delimited(at: index, in: range) {
                flush()
                result += parse(run.content, intent: intent.union(run.intent))
                index = run.end
                continue
            }
            // A run of marks that opens nothing is text, all of it.
            if "*_~".contains(character) {
                let marks = text[index ..< range.upperBound].prefix { $0 == character }
                plain.append(contentsOf: marks)
                index += marks.count
                continue
            }
            plain.append(character)
            index += 1
        }
        flush()
        return result
    }

    private func delimited(
        at index: Int,
        in range: Range<Int>
    ) -> (content: Range<Int>, intent: InlinePresentationIntent, end: Int)? {
        for (mark, intent) in Self.delimiters where matches(mark, at: index, in: range) {
            let start = index + mark.count
            guard start < range.upperBound, !text[start].isWhitespace else { continue }
            // An underscore within a word is a letter of it.
            let isUnderscore = mark.hasPrefix("_")
            if isUnderscore, index > 0, isAlphanumeric(text[index - 1]) { continue }
            var end = start + 1
            while end < range.upperBound {
                if text[end] == "\\" { end += 2; continue }
                if text[end] == "`",
                   let close = closingCode(1, in: end + 1 ..< range.upperBound) {
                    end = close + 1
                    continue
                }
                if matches(mark, at: end, in: range),
                   !text[end - 1].isWhitespace {
                    let after = end + mark.count
                    // The whole of a longer run of the same mark closes a longer opening.
                    let isLonger = after < range.upperBound && text[after] == mark.first
                    let isInWord = isUnderscore && after < text.count && isAlphanumeric(text[after])
                    if !isLonger, !isInWord {
                        return (start ..< end, intent, after)
                    }
                    end += text[end ..< range.upperBound].prefix { $0 == mark.first }.count
                    continue
                }
                end += 1
            }
        }
        return nil
    }

    private func link(at index: Int, in range: Range<Int>) -> (label: Range<Int>, url: URL?, end: Int)? {
        guard let labelEnd = closing("]", opening: "[", from: index + 1, in: range),
              labelEnd + 1 < range.upperBound,
              text[labelEnd + 1] == "(",
              let end = closing(")", opening: "(", from: labelEnd + 2, in: range)
        else { return nil }
        // What follows a space is the link's title.
        let destination = String(text[(labelEnd + 2) ..< end])
            .trimmingCharacters(in: .whitespaces)
            .prefix { !$0.isWhitespace }
        guard !destination.isEmpty else { return nil }
        return (index + 1 ..< labelEnd, URL(string: String(destination), relativeTo: baseURL), end + 1)
    }

    private func closing(_ close: Character, opening: Character, from start: Int, in range: Range<Int>) -> Int? {
        var depth = 0
        var index = start
        while index < range.upperBound {
            switch text[index] {
            case "\\": index += 1
            case opening: depth += 1
            case close where depth == 0: return index
            case close: depth -= 1
            default: break
            }
            index += 1
        }
        return nil
    }

    private func closingCode(_ count: Int, in range: Range<Int>) -> Int? {
        var index = range.lowerBound
        while index < range.upperBound {
            let run = text[index ..< range.upperBound].prefix { $0 == "`" }.count
            if run == count { return index }
            index += max(run, 1)
        }
        return nil
    }

    private func matches(_ mark: String, at index: Int, in range: Range<Int>) -> Bool {
        text[index ..< range.upperBound].starts(with: mark)
    }

    private func isPunctuation(_ character: Character) -> Bool {
        character.isASCII && (character.isPunctuation || character.isSymbol)
    }

    private func isAlphanumeric(_ character: Character) -> Bool {
        character.isLetter || character.isNumber
    }
}

// MARK: - NSAttributedString + AttributedString

extension NSAttributedString {
    /// The attributed string's runs, with the attributes a `Text` draws.
    ///
    /// Foundation's own conversion is not available here, so each attribute is
    /// written under its key, as the conversion would.
    package static func bridging(_ string: AttributedString) -> NSAttributedString {
        typealias Scope = AttributeScopes.OpenSwiftUIAttributes
        let result = NSMutableAttributedString()
        for run in string.runs {
            var attributes: [NSAttributedString.Key: Any] = [:]
            func set(_ name: String, _ value: Any?) {
                attributes[NSAttributedString.Key(name)] = value
            }
            set(Scope.FontAttribute.name, run.font)
            set(Scope.ForegroundColorAttribute.name, run.foregroundColor)
            set(Scope.BackgroundColorAttribute.name, run.backgroundColor)
            set(Scope.StrikethroughStyleAttribute.name, run.strikethroughStyle)
            set(Scope.StrikethroughColorAttribute.name, run.privateStrikethroughColor)
            set(Scope.UnderlineStyleAttribute.name, run.underlineStyle)
            set(Scope.UnderlineColorAttribute.name, run.privateUnderlineColor)
            set(Scope.KerningAttribute.name, run.kern)
            set(Scope.TrackingAttribute.name, run.tracking)
            set(Scope.BaselineOffsetAttribute.name, run.baselineOffset)
            set(Scope.TextScaleAttribute.name, run.textScale)
            set(Scope.SuperscriptAttribute.name, run.superscript)
            set(Scope.FontModifiersAttribute.name, run.fontModifiers)
            attributes[.inlinePresentationIntent] = run.inlinePresentationIntent?.rawValue
            attributes[.kitLink] = run.link
            attributes[.languageIdentifier] = run.languageIdentifier
            result.append(NSAttributedString(
                string: String(string.characters[run.range]),
                attributes: attributes
            ))
        }
        return result
    }

    package var hasAttributes: Bool {
        var hasAttributes = false
        enumerateAttributes(in: NSRange(location: 0, length: length)) { attributes, _, _ in
            hasAttributes = hasAttributes || !attributes.isEmpty
        }
        return hasAttributes
    }

    /// The string with its format specifiers replaced by the arguments, each in
    /// the attributes of its specifier; an attributed one in its own over those.
    package func formatted(locale: Locale, arguments: [any CVarArg]) -> NSAttributedString {
        let specifier = try! NSRegularExpression(
            pattern: #"%(?:%|(?:(\d+)\$)?[-+ #0']*\d*(?:\.\d+)?(?:hh|h|ll|l|q|L|z|t|j)?[@dDiuUxXoOfFeEgGaAcCsSp])"#
        )
        let result = NSMutableAttributedString(attributedString: self)
        let source = string as NSString
        var next = 0
        var replacements: [(NSRange, String)] = [], attributed: [Int: NSAttributedString] = [:]
        for match in specifier.matches(in: string, range: NSRange(location: 0, length: source.length)) {
            var format = source.substring(with: match.range)
            guard format != "%%" else {
                replacements.append((match.range, "%"))
                continue
            }
            let position = match.range(at: 1)
            var index = next
            if position.location != NSNotFound {
                index = Int(source.substring(with: position))! - 1
                format = "%" + format.drop { $0 != "$" }.dropFirst()
            } else {
                next += 1
            }
            guard arguments.indices.contains(index) else { continue }
            if let argument = arguments[index] as? NSAttributedString {
                attributed[replacements.count] = argument
                replacements.append((match.range, argument.string))
                continue
            }
            replacements.append((match.range, String(format: format, locale: locale, arguments: [arguments[index]])))
        }
        for (index, (range, replacement)) in replacements.enumerated().reversed() {
            result.replaceCharacters(in: range, with: replacement)
            guard let argument = attributed[index] else { continue }
            argument.enumerateAttributes(in: NSRange(location: 0, length: argument.length)) { attributes, run, _ in
                result.addAttributes(attributes, range: NSRange(location: range.location + run.location, length: run.length))
            }
        }
        return result
    }
}
#endif
