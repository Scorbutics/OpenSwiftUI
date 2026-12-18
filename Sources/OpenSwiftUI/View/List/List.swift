//
//  List.swift
//  OpenSwiftUI
//
//  Written from the public interface and documentation of SwiftUI's List (MIT), and the oracle's
//  outputs (motu, oracle/): sizes, insets and colours are what the oracle draws.
//  Status: the inset grouped style (iOS's default) at its initial scroll position: sections, rows,
//  separators, row backgrounds and insets. Selection, editing, swipe actions, outlines (children:)
//  and the other styles' own looks are not implemented.
//

public import Foundation
@_spi(ForOpenSwiftUIOnly)
public import OpenSwiftUICore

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
        ListBody(content: content)
    }
}

@available(*, unavailable)
extension List: Sendable {}

enum ListSelection<SelectionValue: Hashable> {
    case none
    case single(Binding<SelectionValue?>?)
    case multiple(Binding<Set<SelectionValue>>?)
    case required(Binding<SelectionValue>)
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

/// The inset grouped list: a grouped background behind a vertical scroll view of sections, each a
/// rounded card of rows.
struct ListBody<Content: View>: View {
    let content: Content

    @Environment(\.pixelLength) private var pixelLength

    var body: some View {
        Group(sections: content) { sections in
            if sections.isEmpty {
                // No rows: nothing drawn and nothing read, 21⅓ tall (the oracle, capture
                // 50331892333: List(_:id:rowContent:) over empty data, a 351 × 21⅓ list with no
                // background and no element).
                Color.clear
                    .frame(height: ListMetrics.emptyHeight)
                    .frame(maxWidth: .infinity)
            } else {
                ScrollView(.vertical) {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(sections) { section in
                            ListSectionView(section: section, pixelLength: pixelLength)
                        }
                    }
                    .padding(.bottom, ListMetrics.sectionGap)
                }
                // A list takes the width it is offered (the oracle: a list in an HStack fills what
                // its siblings leave).
                .frame(maxWidth: .infinity)
                .background(ListMetrics.groupedBackground)
                // A container: its rows are read together, before or after what is beside the list
                // (the oracle: a text beside a list reads after every row).
                .accessibilityElement(children: .contain)
            }
        }
    }
}

enum ListMetrics {
    /// Above a section that has no header (the oracle: the first row's top at 35).
    static let sectionGap: CGFloat = 35
    /// A list with no rows.
    static var emptyHeight: CGFloat { 21 + 1.0 / 3 }
    /// A row's minimum height (the oracle: `defaultMinListRowHeight` is 44).
    static let minRowHeight: CGFloat = 44
    /// The card's inset from the list's edges, and a row's content inset from the card's.
    static let margin: CGFloat = 16
    /// Above and below a row's content (the oracle: a 20.67-high text centred in 44).
    static let rowVerticalInset: CGFloat = 11
    static let cornerRadius: CGFloat = 10

    /// The oracle's grouped background: 242, 242, 247.
    static let groupedBackground = Color(red: 242 / 255, green: 242 / 255, blue: 247 / 255)
    /// The oracle's separator: 198, 198, 200 over white.
    static let separator = Color(red: 60 / 255, green: 60 / 255, blue: 67 / 255, opacity: 0.29)
    static let rowBackground = Color.white
}

struct ListSectionView: View {
    let section: SectionConfiguration
    let pixelLength: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if section.header.isEmpty {
                Color.clear.frame(height: ListMetrics.sectionGap)
            } else {
                ListSectionHeader(header: section.header)
            }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(section.content.enumerated(), id: \.element.id) { pair in
                    ListRow(
                        subview: pair.element,
                        isLast: pair.offset == section.content.count - 1,
                        pixelLength: pixelLength
                    )
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: ListMetrics.cornerRadius))
            .padding(.horizontal, ListMetrics.margin)
            if !section.footer.isEmpty {
                ListSectionFooter(footer: section.footer)
            }
        }
    }
}

/// A section's footer, under its card (the oracle, inset grouped: Section(header:footer:content:)
/// in a List, capture 50331892333: a 34-point cell whose label, in footnote type, in the secondary
/// colour, as written, is 16 from the row's edge and 6 from the cell's top; one element, the whole
/// cell, read after the section's header).
struct ListSectionFooter: View {
    let footer: SubviewsCollection

    static let top: CGFloat = 6
    static let bottom: CGFloat = 12

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(footer) { $0 }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .padding(.leading, ListMetrics.margin)
        .padding(.top, Self.top)
        .padding(.bottom, Self.bottom)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.accessibility, Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilitySortPriority(-2)
        .padding(.horizontal, ListMetrics.margin)
    }
}

/// A section's header, above its card in place of the gap (the oracle, inset grouped: a 39-point
/// cell whose label, in footnote type, uppercased, in the secondary colour, is 16 from the row's
/// edge and 17 from the cell's top; a heading).
struct ListSectionHeader: View {
    let header: SubviewsCollection

    /// The label's top in the cell, and the cell's height below it (the oracle: 17, and 39 in all).
    static let top: CGFloat = 17
    static let bottom: CGFloat = 6

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(header) { $0 }
        }
        .font(.footnote)
        .textCase(.uppercase)
        .foregroundStyle(.secondary)
        .padding(.leading, ListMetrics.margin)
        .padding(.top, Self.top)
        .padding(.bottom, Self.bottom)
        .frame(maxWidth: .infinity, alignment: .leading)
        // One element, the whole cell (the oracle: the heading's frame is the header's cell).
        .contentShape(.accessibility, Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        // Read after the section's rows, as a collection view orders its cells before their
        // header (the oracle: Section(header:) in a List reads its row, then its header).
        .accessibilitySortPriority(-1)
        .padding(.horizontal, ListMetrics.margin)
    }
}

extension SubviewsCollection {
    func enumerated() -> [(offset: Int, element: Subview)] {
        Array(zip(indices, self)).map { (offset: $0.0 - startIndex, element: $0.1) }
    }
}

struct ListRow: View {
    let subview: Subview
    let isLast: Bool
    let pixelLength: CGFloat

    var body: some View {
        let insets = subview[ListRowInsetsTraitKey.self] ?? EdgeInsets(
            top: ListMetrics.rowVerticalInset,
            leading: ListMetrics.margin,
            bottom: ListMetrics.rowVerticalInset,
            trailing: ListMetrics.margin
        )
        let separator = subview[ListRowSeparatorTraitKey.self]
        let showsSeparator = !isLast && separator.visibility != .hidden
        subview
            .padding(insets)
            .frame(maxWidth: .infinity, minHeight: ListMetrics.minRowHeight, alignment: .leading)
            // A row is one element, the whole cell (the oracle: a row's text reads with the row's frame).
            .contentShape(.accessibility, Rectangle())
            .accessibilityElement(children: .combine)
            .background {
                if let background = subview[ListRowBackgroundTraitKey.self] {
                    background
                } else {
                    ListMetrics.rowBackground
                }
            }
            .overlay(alignment: .bottomLeading) {
                if showsSeparator {
                    Rectangle()
                        .fill(separator.tint ?? ListMetrics.separator)
                        .frame(height: pixelLength)
                        .padding(.leading, insets.leading)
                }
            }
    }
}
