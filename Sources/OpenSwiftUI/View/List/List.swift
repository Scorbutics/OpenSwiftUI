//
//  List.swift
//  OpenSwiftUI
//
//  Written from the public interface and documentation of SwiftUI's List (MIT), and the oracle's
//  outputs (motu, oracle/): sizes, insets and colours are what the oracle draws.
//  Status: every style at rest: sections, rows, separators, row backgrounds and insets. Selection,
//  editing, swipe actions and outlines (children:) are not implemented.
//

public import Foundation
@_spi(ForOpenSwiftUIOnly)
@_spi(Headless) public import OpenSwiftUICore

// MARK: - List

/// A container that presents rows of data arranged in a single column, optionally providing the
/// ability to select one or more members.
@available(OpenSwiftUI_v1_0, *)
@MainActor
@preconcurrency
public struct List<SelectionValue, Content>: View where SelectionValue: Hashable, Content: View {
    let content: Content
    let selection: ListSelection<SelectionValue>

    init(selection: ListSelection<SelectionValue>, content: Content) {
        self.selection = selection
        self.content = content
    }

    /// Creates a list with the given content that supports selecting multiple rows.
    @available(OpenSwiftUI_v1_0, *)
    public init(selection: Binding<Set<SelectionValue>>?, @ViewBuilder content: () -> Content) {
        self.init(selection: .multiple(selection), content: content())
    }

    /// Creates a list with the given content that supports selecting a single row.
    @available(OpenSwiftUI_v1_0, *)
    public init(selection: Binding<SelectionValue?>?, @ViewBuilder content: () -> Content) {
        self.init(selection: .single(selection), content: content())
    }

    /// Creates a list with the given content that supports selecting a single row that cannot be
    /// deselected.
    @available(OpenSwiftUI_v4_0, *)
    public init(selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content) {
        self.init(selection: .required(selection), content: content())
    }

    public var body: some View {
        StaticIf(IsInStack.self) { ListBody(content: content, selection: selection.rows) } else: { ListBody(content: content, selection: selection.rows, isInStack: false) }
    }
}

extension List {
    /// One view, whatever its body is made of: what holds it does not read it before it shows it.
    nonisolated public static func _makeViewList(view: _GraphValue<Self>, inputs: _ViewListInputs) -> _ViewListOutputs {
        .unaryViewList(view: view, inputs: inputs)
    }

    nonisolated public static func _viewListCount(inputs: _ViewListCountInputs) -> Int? { 1 }
}

@available(*, unavailable)
extension List: Sendable {}

enum ListSelection<SelectionValue: Hashable> {
    case none
    case single(Binding<SelectionValue?>?)
    case multiple(Binding<Set<SelectionValue>>?)
    case required(Binding<SelectionValue>)
}

/// What a list's selection does with its rows, whatever the type it selects by.
struct ListRowSelection {
    /// Several at once.
    var isMultiple: Bool
    /// Whether the row says what it is selected by: an element of a `ForEach` by its id, another by its tag.
    var isSelectable: (Subview) -> Bool
    var isSelected: (Subview) -> Bool
    /// A row touched: alone out of edit mode, one more or less in it.
    var select: (Subview, _ isEditing: Bool) -> Void
    /// Nothing, as when several could be chosen and editing begins or ends.
    var clear: () -> Void = {}
    /// The one chosen, if one at a time is.
    var chosen: () -> AnyHashable? = { nil }
    /// None chosen any more, if that can be.
    var leave: () -> Void = {}
    /// Chooses a value; false when it is not what the list is selected by.
    var choose: (AnyHashable) -> Bool = { _ in false }
}

/// A selection that can be none is of rows that say what is in it: a `ForEach`'s say their ids alone.
private protocol OptionalSelection {
    static func value(of row: Subview) -> Any?
    /// What it is a selection of, or nothing; and none.
    var chosen: AnyHashable? { get }
    static var none: Self { get }
}

extension Optional: OptionalSelection where Wrapped: Hashable {
    fileprivate static func value(of row: Subview) -> Any? { row.base.traits.tag(for: Wrapped.self) }
    fileprivate var chosen: AnyHashable? { map { AnyHashable($0) } }
}

extension ListSelection {
    private static func value(of row: Subview) -> SelectionValue? {
        if let tag = row.base.traits.tag(for: SelectionValue.self) { return tag }
        // Not cast from what is not there: nothing, as an optional, is a selection.
        guard let id = (SelectionValue.self as? any OptionalSelection.Type)?.value(of: row) else { return nil }
        return id as? SelectionValue
    }

    var rows: ListRowSelection? {
        func rows(_ isMultiple: Bool, _ isSelected: @escaping (SelectionValue) -> Bool, _ clear: @escaping () -> Void = {}, _ select: @escaping (SelectionValue, Bool) -> Void) -> ListRowSelection {
            ListRowSelection(
                isMultiple: isMultiple,
                isSelectable: { Self.value(of: $0) != nil },
                isSelected: { Self.value(of: $0).map(isSelected) ?? false },
                select: { if let value = Self.value(of: $0) { select(value, $1) } },
                clear: clear
            )
        }
        switch self {
        case .none, .single(nil), .multiple(nil): return nil
        case let .single(selection?):
            var one = rows(false, { selection.wrappedValue == $0 }) { value, _ in selection.wrappedValue = value }
            one.chosen = { selection.wrappedValue.map { AnyHashable($0) } }
            one.leave = { if selection.wrappedValue != nil { selection.wrappedValue = nil } }
            one.choose = { ($0.base as? SelectionValue).map { selection.wrappedValue = $0 } != nil }
            return one
        case let .required(selection):
            var one = rows(false, { selection.wrappedValue == $0 }) { value, _ in selection.wrappedValue = value }
            // An optional is one that can be none (ActionHub, motu's ios-apps run 52976059018: chosen as its list comes, the
            // next column is shown).
            if let none = (SelectionValue.self as? any OptionalSelection.Type)?.none as? SelectionValue {
                one.chosen = { (selection.wrappedValue as? any OptionalSelection)?.chosen }
                one.leave = { if one.chosen() != nil { selection.wrappedValue = none } }
            }
            one.choose = { ($0.base as? SelectionValue).map { selection.wrappedValue = $0 } != nil }
            return one
        case let .multiple(selection?):
            // motu's Presses on iOS (run 52182320451): a tap out of edit mode is the row alone; Edit and Done leave none.
            return rows(true, { selection.wrappedValue.contains($0) }, { selection.wrappedValue = [] }) { value, isEditing in
                if !isEditing { selection.wrappedValue = [value] }
                else if selection.wrappedValue.remove(value) == nil { selection.wrappedValue.insert(value) }
            }
        }
    }
}

// MARK: - List without selection

@available(OpenSwiftUI_v1_0, *)
extension List where SelectionValue == Never {
    /// Creates a list with the given content.
    public init(@ViewBuilder content: () -> Content) {
        self.init(selection: .none, content: content())
    }

    /// Creates a list that computes its rows on demand from an underlying collection of
    /// identifiable data.
    public init<Data, RowContent>(
        _ data: Data,
        @ViewBuilder rowContent: @escaping (Data.Element) -> RowContent
    ) where Content == ForEach<Data, Data.Element.ID, RowContent>, Data: RandomAccessCollection,
        RowContent: View, Data.Element: Identifiable {
        self.init(selection: .none, content: ForEach(data, content: rowContent))
    }

    /// Creates a list that identifies its rows based on a key path to the identifier of the
    /// underlying data.
    public init<Data, ID, RowContent>(
        _ data: Data,
        id: KeyPath<Data.Element, ID>,
        @ViewBuilder rowContent: @escaping (Data.Element) -> RowContent
    ) where Content == ForEach<Data, ID, RowContent>, Data: RandomAccessCollection, ID: Hashable,
        RowContent: View {
        self.init(selection: .none, content: ForEach(data, id: id, content: rowContent))
    }

    /// Creates a list that computes its views on demand over a constant range.
    public init<RowContent>(
        _ data: Range<Int>,
        @ViewBuilder rowContent: @escaping (Int) -> RowContent
    ) where Content == ForEach<Range<Int>, Int, RowContent>, RowContent: View {
        self.init(selection: .none, content: ForEach(data, content: rowContent))
    }
}

// MARK: - List with selection over data

@available(OpenSwiftUI_v1_0, *)
extension List {
    /// Creates a list that computes its rows on demand from an underlying collection of
    /// identifiable data, optionally allowing users to select multiple rows.
    public init<Data, RowContent>(
        _ data: Data,
        selection: Binding<Set<SelectionValue>>?,
        @ViewBuilder rowContent: @escaping (Data.Element) -> RowContent
    ) where Content == ForEach<Data, Data.Element.ID, RowContent>, Data: RandomAccessCollection,
        RowContent: View, Data.Element: Identifiable {
        self.init(selection: .multiple(selection), content: ForEach(data, content: rowContent))
    }

    /// Creates a list that computes its rows on demand from an underlying collection of
    /// identifiable data, optionally allowing users to select a single row.
    public init<Data, RowContent>(
        _ data: Data,
        selection: Binding<SelectionValue?>?,
        @ViewBuilder rowContent: @escaping (Data.Element) -> RowContent
    ) where Content == ForEach<Data, Data.Element.ID, RowContent>, Data: RandomAccessCollection,
        RowContent: View, Data.Element: Identifiable {
        self.init(selection: .single(selection), content: ForEach(data, content: rowContent))
    }

    /// Creates a list that identifies its rows based on a key path to the identifier of the
    /// underlying data, optionally allowing users to select multiple rows.
    public init<Data, ID, RowContent>(
        _ data: Data,
        id: KeyPath<Data.Element, ID>,
        selection: Binding<Set<SelectionValue>>?,
        @ViewBuilder rowContent: @escaping (Data.Element) -> RowContent
    ) where Content == ForEach<Data, ID, RowContent>, Data: RandomAccessCollection, ID: Hashable,
        RowContent: View {
        self.init(selection: .multiple(selection), content: ForEach(data, id: id, content: rowContent))
    }

    /// Creates a list that identifies its rows based on a key path to the identifier of the
    /// underlying data, optionally allowing users to select a single row.
    public init<Data, ID, RowContent>(
        _ data: Data,
        id: KeyPath<Data.Element, ID>,
        selection: Binding<SelectionValue?>?,
        @ViewBuilder rowContent: @escaping (Data.Element) -> RowContent
    ) where Content == ForEach<Data, ID, RowContent>, Data: RandomAccessCollection, ID: Hashable,
        RowContent: View {
        self.init(selection: .single(selection), content: ForEach(data, id: id, content: rowContent))
    }
}

// MARK: - ListBody

/// The list's content: a background behind a vertical scroll view of sections. Inset grouped (iOS's
/// default) and sidebar, each section is a rounded card of rows; grouped, its rows go from edge to edge
/// between two separators; plain and inset, every row is in one run on the system background (motu's
/// ListStyleProbe, capture 51113133664: the same list in each style).
struct ListBody<Content: View>: View {
    let content: Content
    var selected: ListRowSelection?

    /// Whether a stack or another container has it, not modifiers alone.
    var isInStack = true

    init(content: Content, selection: ListRowSelection? = nil, isInStack: Bool = true) {
        self.content = content
        selected = selection
        self.isInStack = isInStack
    }

    @Environment(\.navigationSplitNext) private var splitNext

    /// What the selection does; in a split view, choosing a row shows the next column too.
    private var selection: ListRowSelection? {
        guard let splitNext, var selection = selected else { return selected }
        let select = selection.select, choose = selection.choose
        selection.select = { select($0, $1); if !$1 { splitNext.show(true) } }
        selection.choose = { let isChosen = choose($0); if isChosen { splitNext.show(true) }; return isChosen }
        return selection
    }

    @Environment(\.editMode) private var editMode
    @Environment(\.pixelLength) private var pixelLength
    @Environment(\.listStyleKind) private var style
    @Environment(\.isUnderLargeTitle) private var isUnderLargeTitle
    @Environment(\.scrollConfiguration) private var scrollConfiguration
    @Environment(\.listSectionSpacing) private var sectionSpacing

    @Environment(\.navigationPageRoot) private var page

    /// Whether the list begins at the bar, not below something else on the page: its safe area says so, or that nothing but
    /// padding is over it (motu's Elevenths, ios-apps run 53055075686: padded by 16 or 60 its first row is where it begins;
    /// under a text, a colour, or padded in a ZStack, 35 further down).
    @State private var isAtBar = true
    @State private var reveal = ScrollReveal()

    var body: some View {
        // Said before the content is split into rows: a subview keeps what its own view was given.
        Group(sections: content.environment(\.isInListRow, true).environment(\.scrollReveal, reveal).environment(\.listChoosesValue, splitNext == nil ? nil : selection?.choose)) { sections in
            if sections.isEmpty {
                // No rows: nothing drawn and nothing read, 21⅓ tall beside other views (the oracle, capture
                // 50331892333: List(_:id:rowContent:) over empty data, a 351 × 21⅓ list with no
                // background and no element). It takes what it is offered (motu's recording of Harbour, run 51474481705:
                // what the app has behind its empty list is behind the whole page; motu's Twelfths, ios-apps run
                // 53094336233: between two texts, all there is).
                Color.clear
                    .frame(minHeight: ListMetrics.emptyHeight, maxHeight: .infinity)
                    .frame(maxWidth: .infinity)
            } else {
                ScrollView(.vertical) {
                    LazyRows(axis: .vertical, ahead: 0, find: { id in sections.firstIndex { $0.content.firstOffset(withID: id) != nil } }) {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(Array(sections.enumerated()), id: \.element.id) { index, section in
                                ListSectionView(
                                    section: section,
                                    selection: selection,
                                    pixelLength: pixelLength,
                                    style: style,
                                    isFirst: index == 0,
                                    isUnderLargeTitle: index == 0 && isUnderLargeTitle && isAtBar,
                                    followsFooter: index > 0 && !sections[index - 1].footer.isEmpty,
                                    // Asked for, it is instead of the 35 there are (SwiftLift's statistics, run 51857508525: 15).
                                    addedSpacing: index == 0 ? 0 : (sectionSpacing?.value).map { $0 - ListMetrics.sectionGap } ?? 0
                                )
                                // A held header is drawn over the next one, which comes under it (Pins, run 52920385358).
                                .zIndex(style.isPlain ? -Double(index) : 0)
                            }
                        }
                    }
                    .padding(.bottom, style.isPlain ? 0 : style.hasCards ? ListMetrics.endGap : ListMetrics.sectionGap)
                }
                // `contentMargins` at its sides are instead of its cards' own (snap-style's 10, ios-apps-26 run 53273717246).
                .transformEnvironment(\.self) { [style] environment in
                    guard style.hasCards, environment.scrollConfiguration.contentMarginEdges.isSuperset(of: .horizontal) else { return }
                    environment.listCardMargin = environment.scrollConfiguration.contentMargins.leading
                    environment.scrollConfiguration.contentMargins.leading = 0
                    environment.scrollConfiguration.contentMargins.trailing = 0
                }
                // A list takes the width it is offered (the oracle: a list in an HStack fills what
                // its siblings leave).
                .frame(maxWidth: .infinity)
                .onGeometryChange(for: Bool.self, of: { $0.safeAreaInsets.top > 0 }) { isAtBar = $0 || !isInStack && page?.isOneView == true }
                .environment(\.listReveal, reveal)
                .transformPreference(NavigationTitleKey.self) { [isAtBar] in if isAtBar, $0?.title != nil { $0?.isFromRows = true } }
                .background { if let splitNext, let selection { Color.clear.modifier(NavigationSplitSelection(selection: selection, next: splitNext)) } }
                .onChange(of: editMode?.wrappedValue.isEditing == true) { _, _ in selection?.clear() }
                .background(
                    scrollConfiguration.contentBackground == .hidden ? .clear
                        : style.isPlain ? ListMetrics.plainBackground : ListMetrics.groupedBackground
                )
                // A container: its rows are read together, before or after what is beside the list
                // (the oracle: a text beside a list reads after every row).
                .accessibilityElement(children: .contain)
            }
        }
    }
}

extension _ListStyleKind {
    /// Rows in one run on the system background.
    var isPlain: Bool { self == .plain || self == .inset }

    /// Rows in rounded cards, away from the list's edges.
    var hasCards: Bool { !isPlain && self != .grouped }

    /// Whether a button in a row has the text's colour, not the accent's (the oracle: plain, inset and
    /// sidebar; blue in the grouped ones).
    var hasPlainButtons: Bool { isPlain || self == .sidebar }
}

enum ListMetrics {
    /// Above a section that has no header (the oracle: the first row's top at 35), but for the first under a
    /// large title, which begins where the bar ends (motu's RowHeightProbe, capture 51336562188: at 152.33).
    static let sectionGap: CGFloat = 35
    /// Under the last card, scrolled to the end (motu's Fourteenths, ios-apps run 53202176428: 20 over the bottom safe area).
    static let endGap: CGFloat = 20
    /// The same under another section's footer (the oracle: the footer's cell ends at 249, the card
    /// begins at 266.67).
    static var gapUnderFooter: CGFloat { _HeadlessLook.pick(17 + 2.0 / 3, glass: 17 + 1.0 / 3) }
    /// Between a section that has no footer and the next one's header (motu's recordings of Weather, NYTimes,
    /// cronica and github-contributions, run 51463261083: a card ends at 323, the next header's cell begins at
    /// 340.67).
    static let gapUnderCard: CGFloat = 17 + 2.0 / 3
    /// Above a plain list's header (the oracle: its cell begins at 22).
    static let plainHeaderGap: CGFloat = 22
    /// Above it, for the first: none on iOS 26 (motu's TwentySix, ios-apps-26 run 53251533664, which the iOS 26 figures below are
    /// from too: the cell begins at the bar's end, the next ones 22 under the rows before).
    static var firstPlainHeaderGap: CGFloat { _HeadlessLook.pick(plainHeaderGap, glass: 0) }
    /// A list with no rows.
    static var emptyHeight: CGFloat { 21 + 1.0 / 3 }
    /// A row's minimum height (the oracle: `defaultMinListRowHeight` is 44).
    /// iOS 26's is 52 tall with a line of text in it.
    static var minRowHeight: CGFloat { _HeadlessLook.pick(44, glass: 52) }
    /// What a row's content keeps above and below in a row of the minimum height, or else has it grow (the
    /// oracle, motu's RowHeightProbe, capture 51336562188: 34-point content in a 44-point row, 36.67-point
    /// content in one of 58.67; a text editor of one line, 36.33, in one of 44: motu's recording of StrikeOut,
    /// run 51936490132; a header's label has 4).
    static var rowVerticalInset: CGFloat { _HeadlessLook.pick(4, glass: 15) }
    /// Above and below the content of a row that grows (the same capture: 60 in 82, 41.33 in 63.33).
    /// iOS 26: 15, however tall (TwentySix, run 53256070733: 36.7 in 66.7, 30 in 60, 50 in 80).
    static var tallRowVerticalInset: CGFloat { _HeadlessLook.pick(11, glass: 15) }
    static var cornerRadius: CGFloat { _HeadlessLook.pick(10, glass: 26) }
    /// The margin of a list as wide as an iPhone's of 402.
    static var wideMargin: CGFloat { _HeadlessLook.pick(20, glass: 16) }

    /// The card's inset from the list's edges, by the list's width: 16 in one 300 wide, 20 from 322 (motu's Twelfths,
    /// ios-apps run 53094336233; where it changes between the two is the 320 both change at below).
    /// An iPhone narrower than 402 is documented with margins of 16, whatever is on it.
    static func margin(listWidth: CGFloat, window: CGFloat?) -> CGFloat {
        listWidth <= 320 || (window ?? listWidth) < 400 ? 16 : wideMargin
    }

    /// A row's content inset in a cell `width` wide: 16 in one of 320, 20 from 330 (the same run), and in a plain list's.
    static func margin(cellWidth width: CGFloat, hasCards: Bool, window: CGFloat?) -> CGFloat {
        width <= 320 || (window ?? (hasCards ? width + 40 : width)) < 400 ? 16 : wideMargin
    }

    /// The oracle's grouped background: 242, 242, 247.
    static let groupedBackground = Color(_headlessSystem: "systemGroupedBackground")!
    /// The oracle's separator: 198, 198, 200 over white.
    static let selectedBackground = Color(_headlessSystem: "systemGray4")!
    static let separator = Color(_headlessSystem: "separator")!
    /// iOS 26's is a whole point high.
    /// Nor does it reach the row's end.
    static var separatorEnd: CGFloat { _HeadlessLook.pick(0, glass: wideMargin) }
    static func separatorHeight(_ pixelLength: CGFloat) -> CGFloat { _HeadlessLook.pick(pixelLength, glass: 1) }
    /// A row's in a card, and a plain list's: the system's, for the colour scheme and a sheet.
    static let rowBackground = Color(_headlessSystem: "secondarySystemGroupedBackground")!
    static let plainBackground = Color(_headlessSystem: "systemBackground")!
}

private struct ListCardMarginKey: EnvironmentKey { static var defaultValue: CGFloat? { nil } }

extension EnvironmentValues {
    /// The cards' margin the app asked for.
    fileprivate var listCardMargin: CGFloat? {
        get { self[ListCardMarginKey.self] }
        set { self[ListCardMarginKey.self] = newValue }
    }
}

/// A card's place in the list: its margin from both edges, by the list's width.
private struct ListCardLayout: Layout {
    var hasCards: Bool
    var window: CGFloat?
    /// What the app asked for instead, `contentMargins`.
    var given: CGFloat?

    private func margin(_ width: CGFloat?) -> CGFloat {
        hasCards ? given ?? ListMetrics.margin(listWidth: width ?? 0, window: window) : 0
    }

    private func inner(_ proposal: ProposedViewSize) -> ProposedViewSize {
        let margin = margin(proposal.width)
        return ProposedViewSize(width: proposal.width.map { max(0, $0 - 2 * margin) }, height: proposal.height)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let size = subviews.first?.sizeThatFits(inner(proposal)) ?? .zero
        return CGSize(width: size.width + 2 * margin(proposal.width), height: size.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let margin = margin(bounds.width)
        for subview in subviews {
            subview.place(
                at: CGPoint(x: bounds.minX + margin, y: bounds.minY),
                proposal: ProposedViewSize(width: max(0, bounds.width - 2 * margin), height: bounds.height)
            )
        }
    }
}

/// What a cell holds, as wide as the cell it is in: at its leading margin, or, wider than what the insets
/// leave, centred in it and past both its ends (the oracle: a 402-point row in a 362-point card shows its
/// middle 362). Insets left out are the list's own.
private struct ListCellLayout: Layout {
    var hasCards: Bool
    var window: CGFloat?
    var insets: EdgeInsets?
    var top: CGFloat = 0
    var bottom: CGFloat = 0
    var minHeight: CGFloat = 0
    /// What is kept above and below content that `minHeight` does not hold; nil, `top` and `bottom` as ever.
    var tallInset: CGFloat?
    /// What of the cell's width is given to the controls beside its content, while the list is edited.
    var besides: CGFloat = 0
    /// The rest of the row's width is its badge's, as wide as it is.
    var hasBadge = false

    private func resolved(_ width: CGFloat?) -> EdgeInsets {
        if let insets { return insets }
        // (A badge's row in a list as wide as an iPhone's of 402: no narrower one is measured.)
        let margin = hasBadge ? ListMetrics.wideMargin : ListMetrics.margin(cellWidth: (width ?? 0) + besides, hasCards: hasCards, window: window)
        return EdgeInsets(top: top, leading: margin, bottom: bottom, trailing: margin)
    }

    private func height(_ content: CGFloat, _ insets: EdgeInsets) -> CGFloat {
        guard let tallInset else { return max(minHeight, content + insets.top + insets.bottom) }
        if fits(content) { return max(minHeight, self.insets == nil ? 0 : insets.top + insets.bottom) }
        return max(minHeight, content + (self.insets == nil ? 2 * tallInset : insets.top + insets.bottom))
    }

    /// Whether content is in a row of the minimum height, with 4 points over and under it, whatever insets the row was given
    /// (motu's Heights, ios-apps run 53203542991: a text, 20 above and below it, in a row of 44, a colour 36 high, 15 and 15, too; one
    /// of 40 in one of 70).
    private func fits(_ content: CGFloat) -> Bool {
        tallInset != nil && content + 2 * ListMetrics.rowVerticalInset <= minHeight + 0.5
    }

    /// Where the content begins in a cell `width` wide.
    private func leading(_ size: CGSize, _ insets: EdgeInsets, _ width: CGFloat) -> CGFloat {
        insets.leading + min(0, (max(0, width - insets.leading - insets.trailing) - size.width) / 2)
    }

    private func content(_ width: CGFloat?, _ insets: EdgeInsets) -> ProposedViewSize {
        ProposedViewSize(width: width.map { max(0, $0 - insets.leading - insets.trailing) }, height: nil)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let insets = resolved(proposal.width)
        let size = subviews.first?.sizeThatFits(content(proposal.width, insets)) ?? .zero
        return CGSize(
            width: proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? size.width + insets.leading + insets.trailing,
            height: height(size.height, insets)
        )
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let insets = resolved(bounds.width)
        // It is offered the row's height but its insets, whatever the row was measured with: a scroll view 222 tall is 236
        // in its row of 244 (peakfit's symbols, motu's run 52146797938).
        let width = content(bounds.width, insets).width
        for subview in subviews {
            // (Of the minimum height: all but 4 over and under it, whatever its insets: a circle 27 wide, 15 above and below it,
            // is one of 27. Motu's Fourteenths, run 53202176428.)
            let isLow = self.insets != nil && fits(subview.sizeThatFits(ProposedViewSize(width: width, height: nil)).height)
            let proposal = ProposedViewSize(width: width, height: isLow ? minHeight - 2 * ListMetrics.rowVerticalInset : max(0, bounds.height - insets.top - insets.bottom))
            let size = subview.sizeThatFits(proposal)
            let slack = bounds.height - insets.top - insets.bottom - size.height
            // In the minimum height, and moved by half of what its insets differ by, in a row that they alone make higher too
            // (the same run: 30 above and below, a row of 60, the text's middle 22 from its top; 30 above, 37; 30 under, 7).
            let top = isLow ? (minHeight - size.height + insets.top - insets.bottom) / 2 : insets.top + slack / 2
            subview.place(
                at: CGPoint(
                    x: bounds.minX + leading(size, insets, bounds.width),
                    y: bounds.minY + top
                ),
                proposal: proposal
            )
        }
    }

    /// A row's separator begins at its text, whatever is before it, or else at its content (the oracle,
    /// motu's RowHeightProbe, capture 51336562188: at the text beside a 60-point colour; at the margin under
    /// a colour alone); a guide the content sets is followed.
    func explicitAlignment(
        of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) -> CGFloat? {
        guard guide == .listRowSeparatorLeading || guide == .listRowSeparatorTrailing, let subview = subviews.first else { return nil }
        let insets = resolved(bounds.width)
        let content = subview.dimensions(in: content(bounds.width, insets))
        let start = leading(CGSize(width: content.width, height: content.height), insets, bounds.width)
        if let explicit = content[explicit: guide] { return start + explicit }
        guard guide == .listRowSeparatorLeading else { return nil }
        return content[explicit: .leadingText].map { start + $0 } ?? insets.leading
    }
}

/// A row, and the separators at its edges: each from the row's leading guide for them to its trailing one.
private struct ListRowLines: Layout {
    struct Line: LayoutValueKey, Equatable {
        static var defaultValue: Line? { nil }

        var edge: VerticalEdge
        /// Whether it begins at the cell's own edge.
        var isWhole: Bool
        /// How far from the row's end it ends, where the row sets no guide of its own.
        var end: CGFloat = 0
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews.first?.sizeThatFits(proposal) ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let row = subviews.first else { return }
        let size = ProposedViewSize(bounds.size)
        row.place(at: bounds.origin, proposal: size)
        guard subviews.count > 1 else { return }
        let guides = row.dimensions(in: size)
        for subview in subviews.dropFirst() {
            guard let line = subview[Line.self] else { continue }
            let leading = line.isWhole ? 0 : guides[.listRowSeparatorLeading]
            let trailing = line.isWhole ? bounds.width : guides[explicit: .listRowSeparatorTrailing] ?? guides[.listRowSeparatorTrailing] - line.end
            subview.place(
                at: CGPoint(x: bounds.minX + leading, y: line.edge == .top ? bounds.minY : bounds.maxY),
                anchor: line.edge == .top ? .topLeading : .bottomLeading,
                proposal: ProposedViewSize(width: max(0, trailing - leading), height: nil)
            )
        }
    }
}

struct ListSectionView: View {
    let section: SectionConfiguration
    let selection: ListRowSelection?
    @Environment(\.listCardMargin) private var given
    let pixelLength: CGFloat
    let style: _ListStyleKind
    let isFirst: Bool
    /// Whether the section is the first, at a bar whose large title is over it.
    let isUnderLargeTitle: Bool
    let followsFooter: Bool
    /// More between it and the section before, or less.
    let addedSpacing: CGFloat

    @Environment(\._headlessWindow) private var window
    @Environment(\.headerProminence) private var prominence

    var body: some View {
        let rows = section.content.enumerated()
        // A plain list's footer is a row like the others; an inset one's, drawn as its header is.
        let footerIsRow = style == .plain
        VStack(alignment: .leading, spacing: 0) {
            if !section.header.isEmpty {
                ListSectionHeader(header: section.header, style: style, isProminent: (section.header.first?[ListHeaderProminenceTraitKey.self] ?? section.content.first?[ListHeaderProminenceTraitKey.self] ?? prominence) == .increased, isFirst: isFirst)
                    // The section before keeps a footer's room, though it has none.
                    .padding(.top, isFirst || followsFooter || style.isPlain ? 0
                        // (iOS 26: what was asked for is over the header: snap-style's 28, ios-apps-26 run 53273717246.)
                        : max(0, _HeadlessLook.isGlass && addedSpacing != 0 ? ListMetrics.sectionGap + addedSpacing : ListMetrics.gapUnderCard + addedSpacing))
                    .zIndex(1)
            } else if !style.isPlain, !isUnderLargeTitle {
                Color.clear.frame(height: max(0, (followsFooter ? ListMetrics.gapUnderFooter : ListMetrics.sectionGap) + addedSpacing))
            }
            ListCardLayout(hasCards: style.hasCards, window: window?.size.width, given: given) {
                LazyRows(axis: .vertical, ahead: 0, find: { [content = section.content] in content.firstOffset(withID: $0) }) {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(rows, id: \.element.id) { pair in
                            ListRow(
                                subview: pair.element,
                                selection: selection,
                                style: style,
                                top: pair.offset == 0 ? topSeparator : .none,
                                bottom: pair.offset == rows.count - 1 ? lastSeparator : .content,
                                pixelLength: pixelLength
                            )
                        }
                        if footerIsRow {
                            ForEach(section.footer) { footer in
                                ListRow(subview: footer, style: style, top: .none, bottom: .content, pixelLength: pixelLength)
                            }
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: style.hasCards ? ListMetrics.cornerRadius : 0))
            }
            if !section.footer.isEmpty, !footerIsRow {
                ListSectionFooter(footer: section.footer, style: style)
            }
        }
        .pinnedSection()
    }

    /// Above the section's first row: a grouped list's from edge to edge; a plain list's under a header, or
    /// at the list's top (the oracle: none above a section that has no header, after another's footer).
    private var topSeparator: ListRow.Separator {
        if style == .grouped { return .cell }
        return style.isPlain && (isFirst || !section.header.isEmpty) && !_HeadlessLook.isGlass ? .content : .none
    }

    private var lastSeparator: ListRow.Separator {
        if style == .grouped { return .cell }
        return style.isPlain ? .content : .none
    }
}

/// A section's footer, under its card (the oracle, inset grouped: Section(header:footer:content:)
/// in a List, capture 50331892333: a 34-point cell whose label, in footnote type, in the secondary
/// colour, as written, is at the row's margin and 6 from the cell's top; one element, the whole
/// cell, read after the section's header). In an inset list, it is drawn as the header is.
struct ListSectionFooter: View {
    @Environment(\._headlessWindow) private var window
    @Environment(\.listCardMargin) private var given
    let footer: SubviewsCollection
    let style: _ListStyleKind

    static var top: CGFloat { _HeadlessLook.pick(6, glass: 6) }
    static var bottom: CGFloat { _HeadlessLook.pick(12, glass: 7 + 2.0 / 3) }

    var body: some View {
        ListCardLayout(hasCards: style.hasCards, window: window?.size.width, given: given) {
            ListCellLayout(
                hasCards: style.hasCards, window: window?.size.width,
                // Its own, as a row's (github-contributions's footer, run 51463261083: 16 above and below).
                insets: footer.first?[ListRowInsetsTraitKey.self],
                top: style.isPlain ? ListSectionHeader.plainInset : Self.top,
                bottom: style.isPlain ? ListSectionHeader.plainInset : Self.bottom
            ) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(footer) { $0 }
                }
            }
            .font(style.isPlain ? ListSectionHeader.plainFont : .footnote.inLabel)
            .foregroundStyle(.secondary)
            .contentShape(.accessibility, Rectangle())
            .accessibilityElement(children: .combine)
            .accessibilitySortPriority(-2)
        }
    }
}

/// A section's header, above its card in place of the gap (the oracle, inset grouped: a 39-point
/// cell whose label, in footnote type, uppercased, in the secondary colour, is at the row's
/// margin and 17 from the cell's top; a heading). In a plain list, as written, in semibold subheadline
/// type, in a 26.33-point cell 22 below what is over it (capture 51113133664).
struct ListSectionHeader: View {
    @Environment(\._headlessWindow) private var window
    @Environment(\.listCardMargin) private var given
    let header: SubviewsCollection
    let style: _ListStyleKind
    var isProminent = false
    /// Whether it is the list's first.
    var isFirst = false

    /// The label's top in the cell, and the cell's height below it (the oracle: 17, and 39 in all).
    /// iOS 26's is 40⅓ tall, in a card's list and in a plain one: as written, in semibold body type.
    static var top: CGFloat { _HeadlessLook.pick(17, glass: 10) }
    static var bottom: CGFloat { _HeadlessLook.pick(6, glass: 10) }
    static var plainInset: CGFloat { _HeadlessLook.pick(4, glass: 10) }
    static var plainFont: Font { _HeadlessLook.pick(.subheadline.weight(.semibold).inLabel, glass: glassFont) }
    static var glassFont: Font { .system(.body, weight: .semibold) }

    /// Whether something in it is pressed: then each of its views is read, not the header as one (ProFlix's, run
    /// 51857508525).
    @State private var hasButton = false

    @Environment(\.scrollHost) private var host

    /// `headerProminence(.increased)`: the title of what is under it, in its own case (motu's Presses, run 52182320451: 43
    /// tall where the others are 38⅔, 4⅓ under the section before).
    static var prominentFont: Font { .system(size: 20, weight: .semibold) }

    var body: some View {
        ListCardLayout(hasCards: style.hasCards, window: window?.size.width, given: given) {
            ListCellLayout(
                hasCards: style.hasCards, window: window?.size.width,
                insets: header.first?[ListRowInsetsTraitKey.self],
                top: style.isPlain ? Self.plainInset : isProminent ? 11 : Self.top,
                bottom: style.isPlain ? Self.plainInset : isProminent ? 8 : Self.bottom
            ) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(header) { $0 }
                }
            }
            .font(isProminent ? Self.prominentFont : style.isPlain ? Self.plainFont : _HeadlessLook.pick(.footnote.inLabel, glass: Self.glassFont))
            .textCase(style.isPlain || isProminent || _HeadlessLook.isGlass ? nil : .uppercase)
            // A label in it is as anywhere, not as in a row.
            .environment(\.isInListRow, false)
            .environment(\.isInListHeader, true)
            // The label's default only: a button in a header keeps its tint.
            .defaultForegroundStyle(isProminent ? HierarchicalShapeStyle.primary : .secondary)
            // One element, the whole cell (the oracle: the heading's frame is the header's cell).
            .contentShape(.accessibility, Rectangle())
            .accessibilityElement(children: hasButton ? .contain : .combine)
            .accessibilityAddTraits(hasButton ? [] : .isHeader)
            .onPreferenceChange(ListHeaderButtonKey.self) { hasButton = $0 }
            // Held at the list's top, its rows show through it as through a bar (motu's Pins, run 52916160210).
            .background { if style.isPlain { BarBackground().shownWhileHeld(below: ListMetrics.plainHeaderGap) } }
            .pinned(style.isPlain, along: .vertical, by: host, untilNext: ListMetrics.plainHeaderGap)
            // Read after the section's rows, as a collection view orders its cells before their
            // header (the oracle: Section(header:) in a List reads its row, then its header).
            .accessibilitySortPriority(-1)
        }
        .padding(.top, style.isPlain ? isFirst ? ListMetrics.firstPlainHeaderGap : ListMetrics.plainHeaderGap : 0)
    }
}

extension SubviewsCollection {
    /// Its views and where they are in it, each made when it is asked for.
    func enumerated() -> EnumeratedSubviews { EnumeratedSubviews(base: self) }
}

struct EnumeratedSubviews: RandomAccessCollection {
    var base: SubviewsCollection

    var startIndex: Int { 0 }
    var endIndex: Int { base.count }

    subscript(position: Int) -> (offset: Int, element: Subview) {
        (offset: position, element: base[base.index(base.startIndex, offsetBy: position)])
    }
}

struct ListRow: View {
    /// A line at the row's edge: none, from its content's leading edge, or from the cell's own.
    enum Separator { case none, content, cell }

    let subview: Subview
    var selection: ListRowSelection?
    let style: _ListStyleKind
    let top: Separator
    let bottom: Separator
    let pixelLength: CGFloat

    /// (pocketchem's 24, motu's ios-apps run 52839443848: rows of 42⅓, a line and its insets.)
    @Environment(\._headlessWindow) private var window
    @Environment(\.defaultMinListRowHeight)
    private var minHeight

    @Environment(\.editMode)
    private var editMode

    @Environment(\.rowMenu)
    private var rowMenu

    /// While editing: its delete button is shown, its red one having been touched.
    @State
    private var isDeleting = false

    @State
    private var link = ListRowLink()

    /// What a finger that holds the row, or goes across it, does.
    @State
    private var hold = RowGestures.Row()

    @State
    private var isMenuOpen = false

    var body: some View {
        let isSelectable = selection?.isSelectable(subview) == true
        let insets = subview[ListRowInsetsTraitKey.self]
        let isEditing = editMode?.wrappedValue.isEditing == true
        let separator = subview[ListRowSeparatorTraitKey.self]
        let tint = separator.tint ?? ListMetrics.separator
        let isTicked = isEditing && isSelectable && selection?.isMultiple == true
        let isDeletable = isEditing && !isTicked && deletion?.onDelete != nil
        let actions = subview[RowActionsTraitKey.self]
        let menu = isEditing ? nil : link.menu ?? rowMenu?.menu(subview)
        let isMovable = isEditing && subview[OnMoveTraitKey.self] != nil && !subview[IsMoveDisabledTraitKey.self]
        ListRowLines {
            HStack(spacing: 0) {
                if isDeletable {
                    deleteControl
                } else if isTicked {
                    tick
                }
                ListCellLayout(
                    hasCards: style.hasCards, window: window?.size.width,
                    insets: insets,
                    top: ListMetrics.rowVerticalInset,
                    bottom: ListMetrics.rowVerticalInset,
                    minHeight: minHeight,
                    tallInset: ListMetrics.tallRowVerticalInset,
                    besides: (isDeletable || isTicked ? Self.deleteWidth : 0) + (isMovable ? Self.moveWidth : 0),
                    hasBadge: link.follow == nil && link.badge != nil
                ) {
                    subview
                }
                .background {
                    // To a screen reader the row's one action is its link's, hidden though it is.
                    if let follow = link.follow, !isEditing, !link.isReadApart {
                        // Read after the row's content, whose label a second action would take away.
                        Color.clear.accessibilityElement().accessibilityAction { follow() }
                            .accessibilitySortPriority(-1)
                    }
                }
                // What a row holds alone is read as the whole cell (the oracle: a row's text reads with the row's
                // frame), and a link's label together; several things are read one by one, each where it is
                // (motu's RowHeightProbe, capture 51336562188: two texts in a stack, a stepper's buttons).
                .contentShape(.accessibility, Rectangle())
                .accessibilityElement(children: link.follow == nil || link.isReadApart ? .listRow : .combine)
                .accessibilityAddTraits(link.follow == nil || link.isReadApart ? [] : .isButton)
                if link.follow == nil, let badge = link.badge {
                    badge
                        .foregroundStyle(.secondary)
                        .padding(.trailing, isMovable ? 0 : ListMetrics.wideMargin)
                }
                if isMovable {
                    Image(systemName: "line.3.horizontal")
                        .font(.system(size: 22))
                        .foregroundStyle(.tertiary)
                        // Its middle as far from the cell's edge as it moves the content from there.
                        .frame(width: 2 * Self.moveWidth)
                        .frame(width: Self.moveWidth, alignment: .trailing)
                        .accessibilityHidden(true)
                }
                if isEditing, isDeleting { deleteButton }
            }
            .modifier(RowInsertion(action: subview[OnInsertTraitKey.self], offset: subview.base.traits[DynamicViewContentOffsetTraitKey.self]))
            .contentShape(Rectangle())
            .gesture(TapGesture().onEnded {
                if !isEditing {
                    link.press()
                    rowMenu?.action?(subview)
                }
                if isSelectable { selection?.select(subview, isEditing) }
            }, including: isSelectable || (link.isPressable || rowMenu?.action != nil) && !isEditing ? .all : .subviews)
            .highPriorityGesture(HeadlessContextMenu.press.onEnded { _ in isMenuOpen = true }, including: menu == nil ? .subviews : .all)
            .background {
                if let menu {
                    Color.clear.modifier(OpensContextMenu(isPresented: $isMenuOpen, content: menu, cornerRadius: ListMetrics.cornerRadius))
                }
            }
            .onPreferenceChange(ListRowLinkKey.self) { link = $0 }
            .transformPreference(ListRowLinkKey.self) { $0 = ListRowLink() }
            .onChange(of: isEditing) { _, _ in isDeleting = false }
            .background {
                if isSelectable, selection?.isSelected(subview) == true {
                    ListMetrics.selectedBackground
                } else if let background = subview[ListRowBackgroundTraitKey.self] {
                    background
                } else {
                    style.isPlain ? ListMetrics.plainBackground : ListMetrics.rowBackground
                }
            }
            .modifier(RowHold(
                row: hold, actions: actions, deletion: deletion,
                movement: subview[OnMoveTraitKey.self] == nil ? nil : movement, isEditing: isEditing, hasMenu: menu != nil
            ))
            // A grouped section's first and last lines, from edge to edge, are the section's too (TinniPal, motu's run
            // 52068125286: `listSectionSeparator(.hidden)` leaves none).
            let section = subview[ListSectionSeparatorTraitKey.self]
            if separator.isShown(.top), top != .none, top != .cell || section.isShown(.top) { line(.top, top, tint) }
            if separator.isShown(.bottom), bottom != .none, bottom != .cell || section.isShown(.bottom) { line(.bottom, bottom, tint) }
        }
    }

    private var deletion: DeleteInteraction? { subview.base.traits.deleteInteraction }

    private var movement: MoveInteraction? {
        let traits = subview.base.traits
        guard let offset = traits[DynamicViewContentOffsetTraitKey.self], let id = traits[DynamicViewContentIDTraitKey.self] else { return nil }
        return MoveInteraction(onMove: traits.onMove, clipBackground: false, sourceOffsets: IndexSet(integer: offset), contentID: id)
    }

    /// In edit mode, whether the row is one of those selected.
    private var tick: some View {
        let isSelected = selection?.isSelected(subview) == true
        return Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
            .font(.system(size: 22))
            .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
            .accessibilityHidden(true)
            .padding(.leading, 21)
            .frame(width: Self.deleteWidth, alignment: .leading)
    }

    /// How far the delete button and the grip move the row's content from the cell's edges (motu's recording of
    /// Weather, run 51463261083, a cell from 20 to 382: its text at 80, its disclosure ending 32 before where it
    /// is at rest; the red button's middle at 52, the grip's at 350, 22 wide).
    private static var deleteWidth: CGFloat { 40 }
    private static var moveWidth: CGFloat { 32 }

    /// The red button before a row that can be deleted, while its list is edited: it shows the row's delete
    /// button (UITableView's documented editing).
    private var deleteControl: some View {
        Button {
            withAnimation { isDeleting.toggle() }
        } label: {
            Circle().fill(Color.red)
                .frame(width: 22, height: 22)
                .overlay { Capsule().fill(Color.white).frame(width: 11, height: 2) }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Remove"))
        .padding(.leading, 21)
        .frame(width: Self.deleteWidth, alignment: .leading)
    }

    private var deleteButton: some View {
        Button {
            withAnimation { deletion?.delete() }
        } label: {
            Text("Delete")
                .foregroundStyle(.white)
                .frame(width: 74)
                .frame(maxHeight: .infinity)
                .background { Color.red }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func line(_ edge: VerticalEdge, _ separator: Separator, _ tint: Color) -> some View {
        Rectangle().fill(tint).frame(height: ListMetrics.separatorHeight(pixelLength))
            .layoutValue(key: ListRowLines.Line.self, value: ListRowLines.Line(edge: edge, isWhole: separator == .cell, end: ListMetrics.separatorEnd))
    }
}

/// What touching a row does, as the navigation link in it says.
struct ListRowLink: Equatable {
    /// What is shown when the row is held.
    var menu: ContextMenuContent?
    /// What the row says at its end, where a link does not say it.
    var badge: Text?
    var follow: (() -> Void)?
    /// How many navigation links are in it.
    var links = 0
    /// The row's buttons of the default style, which a touch anywhere in it presses.
    var buttons: [ListRowButton] = []

    static func == (lhs: ListRowLink, rhs: ListRowLink) -> Bool {
        (lhs.follow == nil) == (rhs.follow == nil) && lhs.badge == rhs.badge && lhs.menu === rhs.menu && lhs.links == rhs.links && lhs.buttons.map(ObjectIdentifier.init) == rhs.buttons.map(ObjectIdentifier.init)
    }

    /// Several links in one row (a title with one, over posters that are each one) are read one by one, not as the row's
    /// (motu's recording of Movies, run 52689017566).
    var isReadApart: Bool { links > 1 }

    var isPressable: Bool { follow != nil || !buttons.isEmpty }

    func press() {
        if let follow { follow() } else { for button in buttons { button.trigger() } }
    }
}

final class ListRowButton {
    var trigger: () -> Void = {}
}

struct ListRowLinkKey: PreferenceKey {
    static var defaultValue: ListRowLink { ListRowLink() }

    static func reduce(value: inout ListRowLink, nextValue: () -> ListRowLink) {
        let next = nextValue()
        if value.follow == nil { value.follow = next.follow }
        if value.badge == nil { value.badge = next.badge }
        if value.menu == nil { value.menu = next.menu }
        value.links += next.links
        value.buttons += next.buttons
    }
}

private struct IsInListRowKey: EnvironmentKey {
    static var defaultValue: Bool { false }
}

/// What is in a list's row asks for no more height than a text there (TwentySix, ios-apps-26 run 53256070733: a switch of 28,
/// a stepper of 32 and a label's symbol, each in a row of 52, its room above and below 15).
struct LowInRow: ViewModifier {
    var by: CGFloat

    func body(content: Content) -> some View {
        if _HeadlessLook.isGlass { content.padding(.vertical, -by) } else { content }
    }
}

extension EnvironmentValues {
    /// Whether the view is in a list's row, where a navigation link shows a disclosure indicator.
    var isInListRow: Bool {
        get { self[IsInListRowKey.self] }
        set { self[IsInListRowKey.self] = newValue }
    }
}

struct ListHeaderButtonKey: PreferenceKey {
    static var defaultValue: Bool { false }
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

private struct IsInListHeaderKey: EnvironmentKey {
    static var defaultValue: Bool { false }
}

extension EnvironmentValues {
    var isInListHeader: Bool {
        get { self[IsInListHeaderKey.self] }
        set { self[IsInListHeaderKey.self] = newValue }
    }
}

/// The chevron at the end of a row that leads somewhere, in the tertiary label colour: 7 by 12 points,
/// 8 after what comes before it, its box ending at the row's margin (motu's ListStyleProbe, capture
/// 51113133664).
struct ListDisclosure: View {
    static let gap: CGFloat = 8

    var body: some View {
        Image(systemName: "chevron.forward")
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.tertiary)
            .accessibilityHidden(true)
    }
}
