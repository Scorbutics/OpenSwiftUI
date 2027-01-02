//
//  TextEditor.swift
//  OpenSwiftUI
//
//  Status: WIP. A text editor at rest, as an iPhone draws it (motu oracle, ApiCases
//  `TextEditor.init(text:)`): as wide and as tall as it is offered, its text from its top leading
//  corner, 5 points in from the sides and 8⅓ from the top and bottom (one line of body text: 37⅓
//  tall). One accessibility element, read as its text. Editing, scrolling and selection are not
//  implemented.

public import Foundation
public import OpenSwiftUICore

// MARK: - TextEditor

/// A view that can display and edit long-form text.
@available(OpenSwiftUI_v2_0, *)
@available(tvOS, unavailable)
@available(watchOS, unavailable)
public struct TextEditor: View {
    var text: String
    /// Takes a new text, as typed.
    var edit: ((String) -> Void)?
    /// The text as it is now, whichever this view was made with: the app may change it as it is edited.
    private var bound: Binding<String>
    /// The text with its attributes, when the app keeps them.
    private var attributed: AttributedString?

    private var shown: Text { attributed.map { Text($0) } ?? Text(verbatim: text) }

    #if !canImport(Darwin)
    @State private var isEditing = false
    @Environment(\.scrollConfiguration) private var scroll
    #endif

    static let horizontalInset: CGFloat = 5

    static var verticalInset: CGFloat { 8 + 1.0 / 3 }

    /// Creates a plain text editor.
    public init(text: Binding<String>) {
        self.text = text.wrappedValue
        edit = { text.wrappedValue = $0 }
        bound = text
    }

    /// Creates a plain text editor whose selection is bound.
    @available(OpenSwiftUI_v6_0, *)
    public init(text: Binding<String>, selection: Binding<TextSelection?>) {
        self.text = text.wrappedValue
        edit = { text.wrappedValue = $0 }
        bound = text
    }

    /// Creates an editor of a text with attributes: typed text has those of the characters it is put after.
    @available(OpenSwiftUI_v7_0, *)
    public init(text: Binding<AttributedString>, selection: Binding<AttributedTextSelection>? = nil) {
        let characters = Binding<String>(
            get: { String(text.wrappedValue.characters) },
            set: { text.wrappedValue.type($0) }
        )
        self.text = characters.wrappedValue
        attributed = text.wrappedValue
        edit = { characters.wrappedValue = $0 }
        bound = characters
    }

    public var body: some View {
        #if canImport(Darwin)
        editor
        #else
        editor.modifier(HeadlessEditing(text: bound, isMultiline: true, isEditing: $isEditing))
        #endif
    }

    /// The text, and the caret at its end. An empty one is still a line high (motu's recording of StrikeOut, run 51936490132).
    private var words: Text {
        #if canImport(Darwin)
        Text(verbatim: text.isEmpty ? " " : text)
        #else
        isEditing ? shown + Text(verbatim: "|").foregroundStyle(.tint) : text.isEmpty ? Text(verbatim: " ") : shown
        #endif
    }

    #if !canImport(Darwin)
    @Environment(\.isUnderLargeTitle) private var isUnderLargeTitle
    @Environment(\.scrollHost) private var host
    @Environment(\.isInListRow) private var isInListRow

    private var isInOwnFont: Bool { isUnderLargeTitle || (host == nil && !isInListRow) }

    /// In a list or a scroll view, what a height is not offered to is as high as its lines are in the system's 12-point font, whatever its own (motu's
    /// Fourteenths and Heights, ios-apps runs 53202176428 and 53203542991: one line 30, three 58 and nine 141 high, a title's three
    /// 58 too), and its text is cut there; in neither (`TextEditor.init(text:)`, capture 50570961671: 37⅓), or on a page with a large title, as high as they are in its own font (the same: 38, 82, and 118
    /// for a title's).
    private var editor: some View {
        EditorHeight(isInOwnFont: isInOwnFont, isAtEnd: isEditing) {
            words
                .padding(.horizontal, Self.horizontalInset)
                .padding(.top, Self.verticalInset)
                .padding(.bottom, 16 - Self.verticalInset)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            // Of its own font or of the other: its lines, one line, and two.
            Group {
                Text(verbatim: text.isEmpty ? " " : text).padding(.horizontal, Self.horizontalInset)
                Text(verbatim: " ")
                Text(verbatim: " \n ")
            }
            .transformEnvironment(\.font) { [isInOwnFont] in if !isInOwnFont { $0 = .system(size: 12) } }
            .hidden()
        }
        .clipped()
        // Its own, over what is behind it, unless it is told to have none (hermes-agent-clients, motu's ios-apps run
        // 52881239734: white in a frame of material).
        .background { if scroll.contentBackground != .hidden { ListMetrics.plainBackground } }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: text))
        .headlessTextInput(edit)
    }
    #else
    private var editor: some View {
        words
            .padding(.horizontal, Self.horizontalInset)
            // A line and 16 points in all.
            .padding(.top, Self.verticalInset)
            .padding(.bottom, 16 - Self.verticalInset)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .contentShape(Rectangle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: text))
            .headlessTextInput(edit)
    }
    #endif
}

@available(*, unavailable)
extension TextEditor: Sendable {}

#if !canImport(Darwin)
/// As large as it is offered, or as high as its lines are, and 16 more. The text is drawn whole from its top, or to its end
/// while it is edited there.
private struct EditorHeight: Layout {
    /// Whether it is measured in the font it is drawn in.
    var isInOwnFont: Bool
    var isAtEnd: Bool

    /// A line of the 12-point font it is measured in otherwise.
    static let line: CGFloat = 13.8

    private func ideal(_ width: CGFloat?, _ subviews: Subviews) -> CGFloat {
        let text = subviews[1].sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        let one = subviews[2].sizeThatFits(.unspecified).height, next = subviews[3].sizeThatFits(.unspecified).height - one
        if isInOwnFont { return text - one + next + 16 }
        return (((text - one) / max(next, 1)).rounded() + 1) * Self.line + 16
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(
            width: proposal.width ?? subviews[0].sizeThatFits(.unspecified).width,
            height: proposal.height ?? ideal(proposal.width, subviews).rounded(.up)
        )
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let offered = ProposedViewSize(width: bounds.width, height: nil)
        let height = subviews[0].sizeThatFits(offered).height
        subviews[0].place(at: CGPoint(x: bounds.minX, y: isAtEnd ? min(bounds.minY, bounds.maxY - height) : bounds.minY), proposal: offered)
        for subview in subviews.dropFirst() { subview.place(at: bounds.origin, proposal: offered) }
    }
}
#endif

// MARK: - AttributedTextSelection

extension AttributedString {
    /// Makes its characters `new`, which differs in one place: what is the same before and after it keeps its attributes.
    fileprivate mutating func type(_ new: String) {
        let old = Array(characters), typed = Array(new)
        let start = zip(old, typed).prefix { $0 == $1 }.count
        let end = zip(old.dropFirst(start).reversed(), typed.dropFirst(start).reversed()).prefix { $0 == $1 }.count
        let from = characters.index(startIndex, offsetBy: start), to = characters.index(startIndex, offsetBy: old.count - end)
        var between = AttributedString(String(typed[start ..< typed.count - end]))
        if start > 0 { between.mergeAttributes(runs[characters.index(before: from)].attributes) }
        replaceSubrange(from ..< to, with: between)
    }
}

/// A selection in a text with attributes: an insertion point with what is typed there, or ranges.
@available(OpenSwiftUI_v7_0, *)
public struct AttributedTextSelection: Equatable, Hashable, Sendable {
    public enum Indices: Equatable, Sendable {
        case insertionPoint(AttributedString.Index)
        case ranges(RangeSet<AttributedString.Index>)
    }

    private var ranges: [Range<AttributedString.Index>] = []
    private var typing = AttributeContainer()

    public init() {}
    public init(range: Range<AttributedString.Index>) { ranges = [range] }
    public init(ranges: RangeSet<AttributedString.Index>) { self.ranges = Array(ranges.ranges) }
    public init(insertionPoint: AttributedString.Index, typingAttributes: AttributeContainer? = nil) {
        ranges = [insertionPoint ..< insertionPoint]
        typing = typingAttributes ?? AttributeContainer()
    }

    // (Neither its indices nor its attributes have a hash on Linux.)
    public func hash(into hasher: inout Hasher) { hasher.combine(ranges.count) }

    public func indices(in text: AttributedString) -> Indices {
        guard let first = ranges.first else { return .insertionPoint(text.endIndex) }
        return ranges.count == 1 && first.isEmpty ? .insertionPoint(first.lowerBound) : .ranges(RangeSet(ranges))
    }

    /// The attributes of what is selected, and of what would be typed.
    public func typingAttributes(in text: AttributedString) -> AttributeContainer {
        guard let first = ranges.first else { return text.runs.last?.attributes ?? typing }
        guard first.isEmpty, typing == AttributeContainer() else { return first.isEmpty ? typing : text[first].runs.first?.attributes ?? typing }
        return first.lowerBound > text.startIndex ? text.runs[text.characters.index(before: first.lowerBound)].attributes : typing
    }

    fileprivate mutating func change(_ text: inout AttributedString, _ body: (inout AttributeContainer) -> Void) {
        if ranges.allSatisfy(\.isEmpty) {
            typing = typingAttributes(in: text)
            return body(&typing)
        }
        for range in ranges {
            for run in text[range].runs {
                var attributes = run.attributes
                body(&attributes)
                text[run.range].setAttributes(attributes)
            }
        }
    }
}

@available(OpenSwiftUI_v7_0, *)
extension AttributedString {
    /// Changes the attributes of what is selected, or of what would be typed.
    public mutating func transformAttributes(in selection: inout AttributedTextSelection, body: (inout AttributeContainer) -> Void) {
        selection.change(&self, body)
    }

    /// The selected part of a text.
    public subscript(selection: AttributedTextSelection) -> AttributedSubstring {
        guard case let .ranges(ranges) = selection.indices(in: self), let first = ranges.ranges.first else { return self[startIndex ..< startIndex] }
        return self[first]
    }
}

// MARK: - TextSelection

/// Represents a selection of text.
@available(OpenSwiftUI_v6_0, *)
public struct TextSelection: Equatable, Hashable {
    /// Indices of a selection in a string.
    public enum Indices: Equatable, Hashable {
        case selection(Range<String.Index>)
        case multiSelection(RangeSet<String.Index>)
    }

    public var indices: Indices

    public var affinity: TextSelectionAffinity { _affinity }

    private var _affinity: TextSelectionAffinity = .automatic

    public init(range: Range<String.Index>) {
        indices = .selection(range)
    }

    public init(ranges: RangeSet<String.Index>) {
        indices = .multiSelection(ranges)
    }

    public init(insertionPoint: String.Index) {
        indices = .selection(insertionPoint ..< insertionPoint)
    }

    public var isInsertion: Bool {
        switch indices {
        case let .selection(range): range.isEmpty
        case let .multiSelection(ranges): ranges.isEmpty
        }
    }
}

@available(*, unavailable)
extension TextSelection: Sendable {}

@available(*, unavailable)
extension TextSelection.Indices: Sendable {}

/// A representation of the direction or association of a selection or
/// cursor relative to a text character.
@available(OpenSwiftUI_v6_0, *)
public enum TextSelectionAffinity: Equatable, Hashable {
    case automatic
    case upstream
    case downstream
}

@available(OpenSwiftUI_v6_0, *)
extension View {
    /// Sets the direction of a selection or cursor relative to a text
    /// character. Nothing selects text here: it changes nothing.
    nonisolated public func textSelectionAffinity(_ affinity: TextSelectionAffinity) -> some View {
        self
    }
}
