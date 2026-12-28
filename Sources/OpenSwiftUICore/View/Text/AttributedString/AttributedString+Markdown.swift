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
        parse(0 ..< text.count, intent: [], linksItself: true)
    }

    /// `linksItself`: whether an address in the text is a link, which it is not in a link's label.
    private func parse(_ range: Range<Int>, intent: InlinePresentationIntent, linksItself: Bool) -> AttributedString {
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
            if character == "^", index + 1 < range.upperBound, text[index + 1] == "[", let inflected = inflected(at: index + 1, in: range) {
                flush()
                var label = parse(inflected.label, intent: intent, linksItself: linksItself)
                if inflected.isInflected { label[InflectKey.self] = true }
                result += label
                index = inflected.end
                continue
            }
            if linksItself, let address = address(at: index, in: range) {
                flush()
                var run = AttributedString(String(text[index ..< address.end]))
                if !intent.isEmpty { run.inlinePresentationIntent = intent }
                run.link = address.url
                result += run
                index = address.end
                continue
            }
            if character == "[", let link = link(at: index, in: range) {
                flush()
                var label = parse(link.label, intent: intent, linksItself: false)
                label.link = link.url
                result += label
                index = link.end
                continue
            }
            if let run = delimited(at: index, in: range) {
                flush()
                result += parse(run.content, intent: intent.union(run.intent), linksItself: linksItself)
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

    /// `^[label](inflect: true)`: its label agrees with the number in it.
    private func inflected(at index: Int, in range: Range<Int>) -> (label: Range<Int>, isInflected: Bool, end: Int)? {
        guard let labelEnd = closing("]", opening: "[", from: index + 1, in: range),
              labelEnd + 1 < range.upperBound, text[labelEnd + 1] == "(",
              let end = closing(")", opening: "(", from: labelEnd + 2, in: range)
        else { return nil }
        let attributes = String(text[(labelEnd + 2) ..< end]).filter { !$0.isWhitespace }
        guard attributes.contains(":") else { return nil }
        return (index + 1 ..< labelEnd, attributes.contains("inflect:true"), end + 1)
    }

    /// An address that is a link as it is written: `https://…`, `www.…` or an e-mail address, not a bare domain (motu's
    /// Twenty, ios-apps run 52254263390); what ends the sentence is not its own.
    private func address(at index: Int, in range: Range<Int>) -> (url: URL, end: Int)? {
        if index > range.lowerBound {
            let before = text[index - 1]
            guard before.isWhitespace || "(*_~".contains(before) else { return nil }
        }
        guard isAlphanumeric(text[index]) else { return nil }
        let word = text[index ..< range.upperBound].prefix { !$0.isWhitespace && $0 != "<" }
        func isDomain(_ domain: ArraySlice<Character>) -> Bool {
            let parts = domain.split(separator: ".", omittingEmptySubsequences: false)
            return parts.count > 1 && parts.allSatisfy { !$0.isEmpty && $0.allSatisfy { isAlphanumeric($0) || $0 == "-" || $0 == "_" } }
        }
        let start = String(word.prefix(8)).lowercased()
        let scheme = start.hasPrefix("https://") ? 8 : start.hasPrefix("http://") ? 7 : start.hasPrefix("www.") ? 0 : nil
        if let scheme {
            var address = word
            while let last = address.last {
                if "?!.,:;*_~'\"".contains(last) { address.removeLast(); continue }
                if last == ")", address.count(where: { $0 == ")" }) > address.count(where: { $0 == "(" }) { address.removeLast(); continue }
                break
            }
            guard address.count > scheme,
                  isDomain(address.dropFirst(scheme).prefix { !"/?#:".contains($0) }),
                  let url = URL(string: (scheme == 0 ? "http://" : "") + String(address)) else { return nil }
            return (url, address.endIndex)
        }
        guard let at = word.firstIndex(of: "@"), at > word.startIndex,
              word[..<at].allSatisfy({ isAlphanumeric($0) || "._+-".contains($0) }) else { return nil }
        var domain = word[(at + 1)...].prefix { isAlphanumeric($0) || "-_.".contains($0) }
        while domain.last == "." { domain.removeLast() }
        guard isDomain(domain), let last = domain.last, isAlphanumeric(last),
              let url = URL(string: "mailto:" + String(text[index ..< domain.endIndex])) else { return nil }
        return (url, domain.endIndex)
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

// MARK: - Inflection

private enum InflectKey: AttributedStringKey {
    typealias Value = Bool
    static let name = "OpenSwiftUIInflect"
}

extension NSAttributedString.Key {
    fileprivate static let inflects = NSAttributedString.Key("OpenSwiftUIInflect")
}

/// English's regular plurals, and its commonest others.
private enum Plural {
    private static let irregular = ["person": "people", "child": "children", "man": "men", "woman": "women", "foot": "feet", "tooth": "teeth", "mouse": "mice", "goose": "geese",
                                    "leaf": "leaves", "life": "lives", "half": "halves", "shelf": "shelves", "wolf": "wolves", "knife": "knives", "loaf": "loaves", "self": "selves",
                                    "hero": "heroes", "potato": "potatoes", "tomato": "tomatoes", "echo": "echoes", "is": "are", "was": "were", "has": "have"]
    private static let same: Set<String> = ["sheep", "fish", "deer", "series", "species", "aircraft", "news"]

    static func of(_ word: String) -> String {
        let lower = word.lowercased()
        if same.contains(lower) || irregular.values.contains(lower) { return word }
        if let plural = irregular[lower] { return word.first?.isUppercase == true ? plural.prefix(1).uppercased() + plural.dropFirst() : plural }
        if lower.hasSuffix("y"), let before = lower.dropLast().last, !"aeiou".contains(before) { return word.dropLast() + "ies" }
        if ["ss", "us", "is", "x", "z", "ch", "sh"].contains(where: lower.hasSuffix) { return word + "es" }
        // One that is plural already stays so.
        return lower.hasSuffix("s") ? word : word + "s"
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
            attributes[.inflects] = run[InflectKey.self]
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

    /// The string whose inflected parts agree with the number in each: of any number but one, the last word is a plural
    /// ("0 symbols", "1 symbol", "5,296 symbols": motu's Twenty, ios-apps run 52254263390). English only.
    package func inflected(locale: Locale) -> NSAttributedString {
        var parts: [NSRange] = []
        enumerateAttribute(.inflects, in: NSRange(location: 0, length: length), options: []) { value, range, _ in
            guard value != nil else { return }
            // One part of several fonts is one part; two that touch have a mark between them.
            if let last = parts.last, NSMaxRange(last) == range.location { parts[parts.count - 1].length += range.length } else { parts.append(range) }
        }
        guard !parts.isEmpty else { return self }
        let result = NSMutableAttributedString(attributedString: self)
        for part in parts.reversed() {
            defer { result.removeAttribute(.inflects, range: NSRange(location: part.location, length: min(part.length, result.length - part.location))) }
            guard locale.identifier.hasPrefix("en") else { continue }
            let text = (string as NSString).substring(with: part)
            guard let digits = text.range(of: #"\d[\d.,\x{a0}\x{202f}]*"#, options: .regularExpression) else { continue }
            let number = text[digits].filter { $0.isNumber || $0 == "." }
            guard Double(String(number)) != 1, let word = text.range(of: #"[A-Za-z]+(?=[^A-Za-z]*$)"#, options: .regularExpression) else { continue }
            result.replaceCharacters(
                in: NSRange(location: part.location + NSRange(word, in: text).location, length: NSRange(word, in: text).length),
                with: Plural.of(String(text[word]))
            )
        }
        return result
    }
}
#endif
