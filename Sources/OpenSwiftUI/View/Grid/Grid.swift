//
//  Grid.swift
//  OpenSwiftUI
//
//  Written from the public interface and documentation of SwiftUI (MIT).
//  Status: WIP. A grid lays out its rows' cells in columns: each column as wide as its widest cell,
//  each row as tall as its tallest, cells placed in theirs by the grid's alignment (a row's own
//  vertical alignment first). The oracle's default spacing between two texts: 8 points between
//  columns, none between rows. A view in a grid that is not in a row spans the grid's width.
//  Cells spanning several columns (gridCellColumns) and column alignments are not laid out yet.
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
            horizontalSpacing: horizontalSpacing ?? 8,
            verticalSpacing: verticalSpacing ?? 0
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

/// The grid's layout: its subviews are its rows' cells in order (a cell in column 0 begins a row)
/// and the views outside rows, each a row of its own across the grid.
private struct GridLayoutView: Layout {
    var alignment: Alignment
    var horizontalSpacing: CGFloat
    var verticalSpacing: CGFloat

    struct Row {
        var cells: [Int]
        var spans: Bool
        var alignment: VerticalAlignment?
    }

    private func rows(_ subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        for index in subviews.indices {
            if let cell = subviews[index][GridCellKey.self] {
                if cell.column == 0 || rows.last?.spans != false {
                    rows.append(Row(cells: [index], spans: false, alignment: cell.rowAlignment))
                } else {
                    rows[rows.count - 1].cells.append(index)
                }
            } else {
                rows.append(Row(cells: [index], spans: true, alignment: nil))
            }
        }
        return rows
    }

    private struct Measures {
        var rows: [Row]
        var widths: [CGFloat]
        var heights: [CGFloat]
        var size: CGSize
    }

    private func measure(_ subviews: Subviews) -> Measures {
        let rows = rows(subviews)
        let columns = rows.filter { !$0.spans }.map(\.cells.count).max() ?? 0
        var widths = [CGFloat](repeating: 0, count: columns)
        for row in rows where !row.spans {
            for (column, index) in row.cells.enumerated() {
                widths[column] = max(widths[column], subviews[index].sizeThatFits(.unspecified).width)
            }
        }
        let columnsWidth = widths.reduce(0, +) + horizontalSpacing * CGFloat(max(0, columns - 1))
        var width = columnsWidth
        var heights: [CGFloat] = []
        for row in rows {
            if row.spans {
                let size = subviews[row.cells[0]].sizeThatFits(ProposedViewSize(width: columnsWidth > 0 ? columnsWidth : nil, height: nil))
                width = max(width, size.width)
                heights.append(size.height)
            } else {
                var height: CGFloat = 0
                for (column, index) in row.cells.enumerated() {
                    height = max(height, subviews[index].sizeThatFits(ProposedViewSize(width: widths[column], height: nil)).height)
                }
                heights.append(height)
            }
        }
        let height = heights.reduce(0, +) + verticalSpacing * CGFloat(max(0, rows.count - 1))
        return Measures(rows: rows, widths: widths, heights: heights, size: CGSize(width: width, height: height))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        measure(subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let measures = measure(subviews)
        var y = bounds.minY
        for (rowIndex, row) in measures.rows.enumerated() {
            let height = measures.heights[rowIndex]
            let vertical = row.alignment ?? alignment.vertical
            if row.spans {
                place(subviews[row.cells[0]], in: CGRect(x: bounds.minX, y: y, width: bounds.width, height: height), horizontal: alignment.horizontal, vertical: vertical)
            } else {
                var x = bounds.minX
                for (column, index) in row.cells.enumerated() {
                    let width = measures.widths[column]
                    place(subviews[index], in: CGRect(x: x, y: y, width: width, height: height), horizontal: alignment.horizontal, vertical: vertical)
                    x += width + horizontalSpacing
                }
            }
            y += height + verticalSpacing
        }
    }

    private func place(_ subview: LayoutSubview, in cell: CGRect, horizontal: HorizontalAlignment, vertical: VerticalAlignment) {
        let size = subview.sizeThatFits(ProposedViewSize(cell.size))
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
        default: y = cell.midY - size.height / 2
        }
        subview.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: ProposedViewSize(size))
    }
}
