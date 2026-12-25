//
//  Grid.swift
//  OpenSwiftUI
//
//  Written from the public interface and documentation of SwiftUI (MIT).
//  Status: WIP. A grid lays out its rows' cells in columns: each column as wide as its widest cell,
//  each row as tall as its tallest, cells placed in theirs by the grid's alignment (a row's own
//  vertical alignment first). The oracle's default spacing between two texts: 8 points between
//  columns, none between rows. A view in a grid that is not in a row spans the grid's width.
//  A cell across several columns gives what it needs more to them evenly; a column no cell of its own is in is
//  empty, its gap kept. (motu's oracle/apps/record/Cells, run 51730380581.)
//

public import OpenSwiftUICore

// MARK: - Grid

/// A container view that arranges other views in a two dimensional layout.
@available(OpenSwiftUI_v4_0, *)

public struct Grid<Content>: View where Content: View {
    var alignment: Alignment
    var horizontalSpacing: CGFloat?
    var verticalSpacing: CGFloat?
    var content: Content

    /// Creates a grid with the specified spacing, alignment, and child views.

    public init(
        alignment: Alignment = .center,
        horizontalSpacing: CGFloat? = nil,
        verticalSpacing: CGFloat? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.alignment = alignment
        self.horizontalSpacing = horizontalSpacing
        self.verticalSpacing = verticalSpacing
        self.content = content()
    }

    public var body: some View {
        GridLayoutView(
            alignment: alignment,
            horizontalSpacing: horizontalSpacing,
            verticalSpacing: verticalSpacing
        ) {
            content
        }
    }
}

@available(*, unavailable)
extension Grid: Sendable {}

// MARK: - GridRow

/// A horizontal row in a two dimensional grid container.
@available(OpenSwiftUI_v4_0, *)

public struct GridRow<Content>: View where Content: View {
    var alignment: VerticalAlignment?
    var content: Content

    /// Creates a horizontal row of child views in a grid.

    public init(alignment: VerticalAlignment? = nil, @ViewBuilder content: () -> Content) {
        self.alignment = alignment
        self.content = content()
    }

    public var body: some View {
        // Each cell says which column it is in; the first begins its row.
        Group(subviews: content) { cells in
            ForEach(cells.indices, id: \.self) { column in
                cells[column].layoutValue(
                    key: GridCellKey.self,
                    value: GridCell(column: column, rowAlignment: alignment)
                )
            }
        }
    }
}

@available(*, unavailable)
extension GridRow: Sendable {}

// MARK: - Layout

/// Where a view is in its row: its column, and the row's own alignment.
struct GridCell: Equatable {
    var column: Int
    var rowAlignment: VerticalAlignment?
}

private struct GridCellKey: LayoutValueKey {
    static let defaultValue: GridCell? = nil
}

/// The point of a cell a view is placed at, set with gridCellAnchor(_:).
private struct GridCellAnchorKey: LayoutValueKey {
    static let defaultValue: UnitPoint? = nil
}

@available(OpenSwiftUI_v4_0, *)
extension View {
    /// Specifies a custom alignment anchor for a view that acts as a grid cell.
    nonisolated public func gridCellAnchor(_ anchor: UnitPoint) -> some View {
        layoutValue(key: GridCellAnchorKey.self, value: anchor)
    }
}

/// How many columns a cell takes, set with gridCellColumns(_:).
private struct GridCellColumnsKey: LayoutValueKey {
    static let defaultValue: Int = 1
}

/// The axes a cell asks its grid no room in, set with gridCellUnsizedAxes(_:).
private struct GridCellUnsizedAxesKey: LayoutValueKey {
    static let defaultValue: Axis.Set = []
}

/// The alignment a cell gives its whole column, set with gridColumnAlignment(_:).
private struct GridColumnAlignmentKey: LayoutValueKey {
    static let defaultValue: HorizontalAlignment? = nil
}

@available(OpenSwiftUI_v4_0, *)
extension View {
    /// Tells a view that acts as a cell in a grid to span the specified number of columns.
    nonisolated public func gridCellColumns(_ count: Int) -> some View {
        layoutValue(key: GridCellColumnsKey.self, value: max(1, count))
    }

    /// Asks grid layouts not to offer the view extra size in the specified axes.
    nonisolated public func gridCellUnsizedAxes(_ axes: Axis.Set) -> some View {
        layoutValue(key: GridCellUnsizedAxesKey.self, value: axes)
    }

    /// Overrides the default horizontal alignment of the grid column that the view appears in.
    nonisolated public func gridColumnAlignment(_ guide: HorizontalAlignment) -> some View {
        layoutValue(key: GridColumnAlignmentKey.self, value: guide)
    }
}

/// The grid's layout: its subviews are its rows' cells in order (a cell in column 0 begins a row)
/// and the views outside rows, each a row of its own across the grid.
private struct GridLayoutView: Layout {
    var alignment: Alignment
    var horizontalSpacing: CGFloat?
    var verticalSpacing: CGFloat?

    struct Cell {
        var index: Int
        var columns: Range<Int>
        var unsized: Axis.Set
    }

    struct Row {
        var cells: [Cell]
        /// A view in no GridRow, across the grid.
        var isWhole: Bool
        var alignment: VerticalAlignment?
    }

    private func rows(_ subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        for index in subviews.indices {
            let subview = subviews[index], unsized = subview[GridCellUnsizedAxesKey.self]
            if let cell = subview[GridCellKey.self] {
                let span = subview[GridCellColumnsKey.self]
                if cell.column == 0 || rows.last?.isWhole != false {
                    rows.append(Row(cells: [], isWhole: false, alignment: cell.rowAlignment))
                }
                let first = rows[rows.count - 1].cells.last?.columns.upperBound ?? 0
                rows[rows.count - 1].cells.append(Cell(index: index, columns: first ..< first + span, unsized: unsized))
            } else {
                rows.append(Row(cells: [Cell(index: index, columns: 0 ..< 0, unsized: unsized)], isWhole: true, alignment: nil))
            }
        }
        let count = rows.compactMap { $0.cells.last?.columns.upperBound }.max() ?? 0
        for index in rows.indices where rows[index].isWhole { rows[index].cells[0].columns = 0 ..< max(1, count) }
        return rows
    }

    private struct Measures {
        var rows: [Row]
        var widths: [CGFloat]
        var heights: [CGFloat]
        /// Where each row's cells meet: their alignment's place, from the row's top.
        var guides: [CGFloat]
        var gaps: [CGFloat]
        var columnGap: CGFloat
        var size: CGSize

        func width(of columns: Range<Int>) -> CGFloat {
            widths[columns].reduce(0, +) + columnGap * CGFloat(max(0, columns.count - 1))
        }
    }

    private func measure(_ proposal: ProposedViewSize, _ subviews: Subviews) -> Measures {
        let rows = rows(subviews)
        let count = rows.compactMap { $0.cells.last?.columns.upperBound }.max() ?? 0
        let columnGap = horizontalSpacing ?? 8
        let columnGaps = columnGap * CGFloat(max(0, count - 1))

        // The columns' widths: what a stack would make of them, the least flexible first.
        let single = (0 ..< count).map { column in
            rows.filter { !$0.isWhole }.flatMap(\.cells).filter { $0.columns == column ..< column + 1 && !$0.unsized.contains(.horizontal) }.map(\.index)
        }
        func width(_ column: Int, _ offered: CGFloat?) -> CGFloat {
            single[column].map { subviews[$0].sizeThatFits(ProposedViewSize(width: offered, height: nil)).width }.max() ?? 0
        }
        var widths: [CGFloat]
        if let offered = proposal.width {
            widths = share(max(0, offered - columnGaps), among: count, size: width)
        } else {
            widths = (0 ..< count).map { width($0, nil) }
        }
        // What a cell across several of them needs more is given to them evenly: it is offered what is left, too.
        for cell in rows.flatMap(\.cells) where cell.columns.count > 1 && !cell.unsized.contains(.horizontal) {
            let gaps = columnGap * CGFloat(cell.columns.count - 1)
            let have = widths[cell.columns].reduce(0, +) + gaps
            let need = subviews[cell.index].sizeThatFits(ProposedViewSize(width: proposal.width.map { have + max(0, $0 - columnGaps - widths.reduce(0, +)) }, height: nil)).width
            guard need > have else { continue }
            for column in cell.columns { widths[column] += (need - have) / CGFloat(cell.columns.count) }
        }

        // The rows' gaps: as far as their views ask to be from each other.
        let gaps = rows.indices.dropFirst().map { index in
            verticalSpacing ?? rows[index - 1].cells.flatMap { above in
                rows[index].cells.filter { $0.columns.overlaps(above.columns) }.map { subviews[above.index].spacing.distance(to: subviews[$0.index].spacing, along: .vertical) }
            }.max() ?? 0
        }
        var measures = Measures(rows: rows, widths: widths, heights: [], guides: [], gaps: gaps, columnGap: columnGap, size: .zero)
        func height(_ row: Int, _ offered: CGFloat?) -> CGFloat {
            line(row, offered).height
        }
        /// A row's height, its tallest cell's, and where that cell has the row's alignment: the others meet it there,
        /// and may reach out of the row.
        func line(_ row: Int, _ offered: CGFloat?) -> (height: CGFloat, guide: CGFloat) {
            var line: (height: CGFloat, guide: CGFloat) = (0, 0)
            for cell in rows[row].cells where !cell.unsized.contains(.vertical) {
                let size = subviews[cell.index].dimensions(in: ProposedViewSize(width: measures.width(of: cell.columns), height: offered))
                if size.height > line.height { line = (size.height, size[rows[row].alignment ?? alignment.vertical]) }
            }
            return line
        }
        let heights: [CGFloat]
        if let offered = proposal.height {
            heights = share(max(0, offered - gaps.reduce(0, +)), among: rows.count, size: height)
        } else {
            heights = rows.indices.map { height($0, nil) }
        }
        measures.heights = heights
        measures.guides = rows.indices.map { line($0, heights[$0]).guide }
        measures.size = CGSize(width: widths.reduce(0, +) + columnGaps, height: heights.reduce(0, +) + gaps.reduce(0, +))
        return measures
    }

    /// The room `total` shared out as a stack does: the least flexible first, each an equal part of what is left.
    private func share(_ total: CGFloat, among count: Int, size: (Int, CGFloat?) -> CGFloat) -> [CGFloat] {
        guard total.isFinite else { return (0 ..< count).map { size($0, total) } }
        let flexibility = (0 ..< count).map { size($0, .infinity) - size($0, 0) }
        var sizes = [CGFloat](repeating: 0, count: count), left = total, remaining = count
        for index in (0 ..< count).sorted(by: { (flexibility[$0], $0) < (flexibility[$1], $1) }) {
            sizes[index] = size(index, max(0, left / CGFloat(remaining)))
            left -= sizes[index]
            remaining -= 1
        }
        return sizes
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        measure(proposal, subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let measures = measure(ProposedViewSize(bounds.size), subviews)
        var y = bounds.minY
        for (rowIndex, row) in measures.rows.enumerated() {
            let height = measures.heights[rowIndex]
            for cell in row.cells {
                let x = bounds.minX + measures.widths[..<cell.columns.lowerBound].reduce(0) { $0 + $1 + measures.columnGap }
                let subview = subviews[cell.index]
                place(
                    subview,
                    in: CGRect(x: x, y: y, width: row.isWhole ? bounds.width : measures.width(of: cell.columns), height: height),
                    horizontal: row.isWhole ? alignment.horizontal : columnAlignment(cell.columns.lowerBound, measures.rows, subviews),
                    vertical: row.alignment ?? alignment.vertical, guide: measures.guides[rowIndex]
                )
            }
            y += height + (rowIndex < measures.gaps.count ? measures.gaps[rowIndex] : 0)
        }
    }

    private func columnAlignment(_ column: Int, _ rows: [Row], _ subviews: Subviews) -> HorizontalAlignment {
        for row in rows where !row.isWhole {
            for cell in row.cells where cell.columns.lowerBound == column {
                if let alignment = subviews[cell.index][GridColumnAlignmentKey.self] { return alignment }
            }
        }
        return alignment.horizontal
    }

    private func place(_ subview: LayoutSubview, in cell: CGRect, horizontal: HorizontalAlignment, vertical: VerticalAlignment, guide: CGFloat) {
        let dimensions = subview.dimensions(in: ProposedViewSize(cell.size))
        let size = CGSize(width: dimensions.width, height: dimensions.height)
        if let anchor = subview[GridCellAnchorKey.self] {
            let x = cell.minX + (cell.width - size.width) * anchor.x
            let y = cell.minY + (cell.height - size.height) * anchor.y
            subview.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: ProposedViewSize(size))
            return
        }
        let x: CGFloat
        switch horizontal {
        case .leading: x = cell.minX
        case .trailing: x = cell.maxX - size.width
        default: x = cell.midX - size.width / 2
        }
        let y: CGFloat
        switch vertical {
        case .top: y = cell.minY
        case .bottom: y = cell.maxY - size.height
        case .center: y = cell.midY - size.height / 2
        default: y = cell.minY + guide - dimensions[vertical]
        }
        subview.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: ProposedViewSize(size))
    }
}
