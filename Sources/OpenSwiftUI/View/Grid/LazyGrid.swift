//
//  LazyGrid.swift
//  OpenSwiftUI
//
//  Status: WIP. Lazy grids, whose items are made a line at a time as they come near what shows (`LazyRows`): columns (or rows) sized from their
//  `GridItem`s as the documentation describes them, items centred in their cells. Measured on the
//  motu oracle (iPhone 16 Pro, iOS 18.5): 8 points between columns by default, between rows what their
//  views ask for (none between texts, 8 between pictures);
//  a grid takes the width it is offered, never less than its columns need, and is as wide as its
//  columns when offered no width.

public import Foundation

// MARK: - GridItem

/// A description of a row or a column in a lazy grid.
@available(OpenSwiftUI_v2_0, *)
public struct GridItem: Equatable, Sendable {
    /// The size in the minor axis of one or more rows or columns in a grid layout.
    public enum Size: Equatable, Sendable {
        /// A single item with the specified fixed size.
        case fixed(CGFloat)
        /// A single flexible item.
        case flexible(minimum: CGFloat = 10, maximum: CGFloat = .infinity)
        /// Multiple items in the space of a single flexible item.
        case adaptive(minimum: CGFloat, maximum: CGFloat = .infinity)
    }

    /// The size of the item, which is the width of a column item or the height of a row item.
    public var size: GridItem.Size
    /// The spacing to the next item.
    public var spacing: CGFloat?
    /// The alignment to use when placing each view.
    public var alignment: Alignment?

    /// Creates a grid item with the provided size, spacing, and alignment properties.
    public init(_ size: GridItem.Size = .flexible(), spacing: CGFloat? = nil, alignment: Alignment? = nil) {
        self.size = size
        self.spacing = spacing
        self.alignment = alignment
    }
}

// MARK: - PinnedScrollableViews

/// A set of view types that may be pinned to the bounds of a scroll view.
@available(OpenSwiftUI_v2_0, *)
public struct PinnedScrollableViews: OptionSet, Sendable {
    public let rawValue: UInt32

    public init(rawValue: UInt32) {
        self.rawValue = rawValue
    }

    /// The header view of each section is pinned.
    public static let sectionHeaders = PinnedScrollableViews(rawValue: 1 << 0)
    /// The footer view of each section is pinned.
    public static let sectionFooters = PinnedScrollableViews(rawValue: 1 << 1)
}

// MARK: - LazyVGrid

/// A container view that arranges its child views in a grid that grows vertically.
@available(OpenSwiftUI_v2_0, *)
public struct LazyVGrid<Content>: View where Content: View {
    var columns: [GridItem]
    var alignment: HorizontalAlignment
    var spacing: CGFloat?
    var pinnedViews: PinnedScrollableViews
    var content: Content

    /// Creates a grid that grows vertically.
    public init(
        columns: [GridItem],
        alignment: HorizontalAlignment = .center,
        spacing: CGFloat? = nil,
        pinnedViews: PinnedScrollableViews = .init(),
        @ViewBuilder content: () -> Content
    ) {
        self.columns = columns
        self.alignment = alignment
        self.spacing = spacing
        self.pinnedViews = pinnedViews
        self.content = content()
    }

    public var body: some View {
        let grid = LazyGrid(tracks: columns, alignment: Alignment(horizontal: alignment, vertical: .top), spacing: spacing, axis: .vertical)
        if pinnedViews.isEmpty {
            grid { content }
        } else {
            PinnedSections(axis: .vertical, pinnedViews: pinnedViews, line: VStackLayout(alignment: alignment, spacing: spacing), spacing: spacing, content: content) { views in
                grid { ForEach(views) { $0 } }
            }
        }
    }
}

@available(*, unavailable)
extension LazyVGrid: Sendable {}

// MARK: - LazyHGrid

/// A container view that arranges its child views in a grid that grows horizontally.
@available(OpenSwiftUI_v2_0, *)
public struct LazyHGrid<Content>: View where Content: View {
    var rows: [GridItem]
    var alignment: VerticalAlignment
    var spacing: CGFloat?
    var pinnedViews: PinnedScrollableViews
    var content: Content

    /// Creates a grid that grows horizontally.
    public init(
        rows: [GridItem],
        alignment: VerticalAlignment = .center,
        spacing: CGFloat? = nil,
        pinnedViews: PinnedScrollableViews = .init(),
        @ViewBuilder content: () -> Content
    ) {
        self.rows = rows
        self.alignment = alignment
        self.spacing = spacing
        self.pinnedViews = pinnedViews
        self.content = content()
    }

    public var body: some View {
        let grid = LazyGrid(tracks: rows, alignment: Alignment(horizontal: .leading, vertical: alignment), spacing: spacing, axis: .horizontal)
        if pinnedViews.isEmpty {
            grid { content }
        } else {
            PinnedSections(axis: .horizontal, pinnedViews: pinnedViews, line: HStackLayout(alignment: alignment, spacing: spacing), spacing: spacing, content: content) { views in
                grid { ForEach(views) { $0 } }
            }
        }
    }
}

@available(*, unavailable)
extension LazyHGrid: Sendable {}

// MARK: - LazyGrid

/// What makes a grid of some views, all of its own or a section's.
private struct LazyGrid {
    var tracks: [GridItem]
    var alignment: Alignment
    var spacing: CGFloat?
    var axis: Axis

    func callAsFunction<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        LazyGridRows(grid: self, content: content())
    }
}

private struct LazyGridRows<Content: View>: View {
    var grid: LazyGrid
    var content: Content
    @State private var line = LazyLine()

    var body: some View {
        LazyRows(axis: grid.axis, line: line, least: grid.tracks.count) {
            LazyGridLayout(tracks: grid.tracks, alignment: grid.alignment, spacing: grid.spacing, axis: grid.axis, line: line) {
                content
            }
        }
    }
}

// MARK: - LazyGridLayout

/// A grid's layout, along its fixed (minor) axis: the tracks (columns of a vertical grid, rows of a
/// horizontal one) share that axis; the items fill them in order, line after line along the other.
private struct LazyGridLayout: Layout {
    var tracks: [GridItem]
    var alignment: Alignment
    var spacing: CGFloat?
    var axis: Axis
    /// Where it says how many items a line has.
    var line: LazyLine

    /// Between two tracks, when the item says nothing (the oracle: 8).
    static let defaultTrackSpacing: CGFloat = 8

    /// One track: where it begins on the minor axis, how wide it is, how its items align.
    struct Track {
        var origin: CGFloat
        var length: CGFloat
        var alignment: Alignment?
    }

    private func minor(_ size: CGSize) -> CGFloat { axis == .vertical ? size.width : size.height }
    private func major(_ size: CGSize) -> CGFloat { axis == .vertical ? size.height : size.width }
    private func minor(_ proposal: ProposedViewSize) -> CGFloat? { axis == .vertical ? proposal.width : proposal.height }

    private func gap(after index: Int) -> CGFloat {
        tracks[index].spacing ?? Self.defaultTrackSpacing
    }

    /// What the tracks need on the minor axis at least.
    private var minimumLength: CGFloat {
        var length: CGFloat = 0
        for (index, item) in tracks.enumerated() {
            switch item.size {
            case let .fixed(size): length += size
            case let .flexible(minimum, _): length += minimum
            case let .adaptive(minimum, _): length += minimum
            }
            if index < tracks.count - 1 { length += gap(after: index) }
        }
        return length
    }

    /// The tracks laid out in `length`: fixed ones first, then the flexible and adaptive ones share
    /// what is left equally, within their bounds; an adaptive one holds as many of its minimum as fit.
    private func layoutTracks(in length: CGFloat) -> [Track] {
        guard !tracks.isEmpty else { return [] }
        var lengths = [CGFloat?](repeating: nil, count: tracks.count)
        var remaining = length
        for index in tracks.indices {
            if index < tracks.count - 1 { remaining -= gap(after: index) }
            if case let .fixed(size) = tracks[index].size {
                lengths[index] = size
                remaining -= size
            }
        }
        // Share among the others, giving a track its bound when its share is outside it.
        var open = tracks.indices.filter { lengths[$0] == nil }
        while !open.isEmpty {
            let share = max(0, remaining) / CGFloat(open.count)
            var clamped = false
            for index in open {
                let (low, high): (CGFloat, CGFloat) = switch tracks[index].size {
                case let .flexible(minimum, maximum): (minimum, maximum)
                // Adaptive: any share from its minimum, made into as many items as fit below.
                case let .adaptive(minimum, _): (minimum, .infinity)
                case let .fixed(size): (size, size)
                }
                if share < low || share > high {
                    let value = share < low ? low : high
                    lengths[index] = value
                    remaining -= value
                    open.removeAll { $0 == index }
                    clamped = true
                    break
                }
            }
            if !clamped {
                for index in open { lengths[index] = share }
                open = []
            }
        }
        // An adaptive track is several: as many of its minimum (and the gap after it) as fit.
        var result: [Track] = []
        var origin: CGFloat = 0
        for index in tracks.indices {
            let item = tracks[index]
            let length = lengths[index] ?? 0
            if case let .adaptive(minimum, maximum) = item.size {
                let gap = gap(after: index)
                var count = max(1, Int(((length + gap) / (minimum + gap)).rounded(.down)))
                var each = (length - gap * CGFloat(count - 1)) / CGFloat(count)
                if each > maximum {
                    count = max(1, Int(((length + gap) / (maximum + gap)).rounded(.up)))
                    each = min(maximum, (length - gap * CGFloat(count - 1)) / CGFloat(count))
                }
                for _ in 0 ..< count {
                    result.append(Track(origin: origin, length: each, alignment: item.alignment))
                    origin += each + gap
                }
            } else {
                result.append(Track(origin: origin, length: length, alignment: item.alignment))
                origin += length + gap(after: index)
            }
        }
        return result
    }

    /// The minor length the grid takes for `proposal`.
    private func length(for proposal: ProposedViewSize, _ subviews: Subviews) -> CGFloat {
        if let offered = minor(proposal), offered.isFinite {
            return max(offered, minimumLength)
        }
        // Offered no height, rows are as tall as their views (ProFlix's cards in a list's row, run 51857508525: 125).
        if axis == .horizontal, !tracks.isEmpty {
            let cells = split(subviews, tracks: tracks.count).filter { !$0.isWhole }.map(\.views)
            return tracks.indices.reduce(0) { length, track in
                let gap = track < tracks.count - 1 ? gap(after: track) : 0
                let (low, high): (CGFloat, CGFloat) = switch tracks[track].size {
                case let .fixed(size): (size, size)
                case let .flexible(minimum, maximum), let .adaptive(minimum, maximum): (minimum, maximum)
                }
                let tallest = low == high ? low : cells.compactMap { track < $0.count ? subviews[$0.lowerBound + track].sizeThatFits(.unspecified).height : nil }.max() ?? low
                return length + gap + min(max(tallest, low), max(high, low))
            }
        }
        return minimumLength
    }

    private func offer(minor: CGFloat) -> ProposedViewSize {
        axis == .vertical ? ProposedViewSize(width: minor, height: nil) : ProposedViewSize(width: nil, height: minor)
    }

    /// A line's views, their sizes, and its major length.
    private struct Line {
        var views: Range<Int>
        /// A section's header or footer: a line of its own, across all the tracks.
        var isWhole: Bool
        var sizes: [CGSize] = []
        var length: CGFloat = 0
    }

    /// Which views are on a line together (the oracle, motu's Touchdown, run 52525879179: a section's header is before its
    /// two rows, as tall as both).
    private func split(_ subviews: Subviews, tracks count: Int) -> [Line] {
        guard count > 0 else { return [] }
        var lines: [Line] = []
        var start = 0
        for index in subviews.indices where subviews[index]._trait(key: IsSectionHeaderTraitKey.self) || subviews[index]._trait(key: IsSectionFooterTraitKey.self) {
            lines += stride(from: start, to: index, by: count).map { Line(views: $0 ..< min($0 + count, index), isWhole: false) }
            lines.append(Line(views: index ..< index + 1, isWhole: true))
            start = index + 1
        }
        return lines + stride(from: start, to: subviews.count, by: count).map { Line(views: $0 ..< min($0 + count, subviews.count), isWhole: false) }
    }

    private func lines(_ subviews: Subviews, tracks: [Track], length: CGFloat) -> [Line] {
        split(subviews, tracks: tracks.count).map { line in
            var line = line
            line.sizes = line.views.map { subviews[$0].sizeThatFits(offer(minor: line.isWhole ? length : tracks[$0 - line.views.lowerBound].length)) }
            line.length = line.sizes.map(major).max() ?? 0
            return line
        }
    }

    /// Between two lines: the spacing asked for, else the most their views prefer.
    private func gaps(_ subviews: Subviews, lines: [Line]) -> [CGFloat] {
        zip(lines, lines.dropFirst()).map { before, after in
            if let spacing { return spacing }
            let pairs = before.isWhole || after.isWhole
                ? before.views.flatMap { a in after.views.map { (a, $0) } }
                : Array(zip(before.views, after.views))
            return pairs.map { subviews[$0].spacing.distance(to: subviews[$1].spacing, along: axis) }.max() ?? 0
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let minorLength = length(for: proposal, subviews)
        let tracks = layoutTracks(in: tracksLength(minorLength))
        let lines = lines(subviews, tracks: tracks, length: minorLength)
        let majorLength = lines.map(\.length).reduce(0, +) + gaps(subviews, lines: lines).reduce(0, +)
        return axis == .vertical ? CGSize(width: minorLength, height: majorLength) : CGSize(width: majorLength, height: minorLength)
    }

    /// What the tracks take of the grid's minor length: all of it when one of them stretches,
    /// else their own lengths (aligned in the grid by its alignment).
    private func tracksLength(_ minorLength: CGFloat) -> CGFloat {
        let stretches = tracks.contains { if case .fixed = $0.size { false } else { true } }
        return stretches ? minorLength : minimumLength
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let minorLength = minor(bounds.size)
        let used = tracksLength(minorLength)
        let tracks = layoutTracks(in: used)
        line.count = max(1, tracks.count)
        let free = max(0, minorLength - used)
        let guide = axis == .vertical ? alignmentFraction(alignment.horizontal) : alignmentFraction(alignment.vertical)
        let minorStart = free * guide
        var majorOrigin: CGFloat = 0
        var index = 0
        let lines = lines(subviews, tracks: tracks, length: minorLength)
        let gaps = gaps(subviews, lines: lines)
        for (row, line) in lines.enumerated() {
            for (column, ideal) in line.sizes.enumerated() {
                let track = line.isWhole ? Track(origin: -minorStart, length: minorLength, alignment: alignment) : tracks[column]
                // What is shorter than its line is offered the line's length: one that stretches fills it (motu's recording
                // of SlidingPuzzle, run 52689017566: an empty tile of `maxHeight: .infinity` beside its row's numbers).
                var offered = offer(minor: track.length), size = ideal
                if major(ideal) < line.length - 0.01 {
                    if axis == .vertical { offered.height = line.length } else { offered.width = line.length }
                    size = subviews[index].sizeThatFits(offered)
                }
                let cellAlignment = track.alignment ?? .center
                let fx = alignmentFraction(cellAlignment.horizontal)
                let fy = alignmentFraction(cellAlignment.vertical)
                let point: CGPoint
                if axis == .vertical {
                    point = CGPoint(
                        x: bounds.minX + minorStart + track.origin + (track.length - size.width) * fx,
                        y: bounds.minY + majorOrigin + (line.length - size.height) * fy
                    )
                } else {
                    point = CGPoint(
                        x: bounds.minX + majorOrigin + (line.length - size.width) * fx,
                        y: bounds.minY + minorStart + track.origin + (track.length - size.height) * fy
                    )
                }
                subviews[index].place(at: point, anchor: .topLeading, proposal: offered)
                index += 1
            }
            majorOrigin += line.length + (row < gaps.count ? gaps[row] : 0)
        }
    }

    private func alignmentFraction(_ alignment: HorizontalAlignment) -> CGFloat {
        alignment == .leading ? 0 : alignment == .trailing ? 1 : 0.5
    }

    private func alignmentFraction(_ alignment: VerticalAlignment) -> CGFloat {
        alignment == .top ? 0 : alignment == .bottom ? 1 : 0.5
    }
}
