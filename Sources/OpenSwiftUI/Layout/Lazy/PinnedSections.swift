//
//  PinnedSections.swift
//  OpenSwiftUI
//
//  Status: WIP. What keeps a section's header at the edge of its scroll view while its rows go by, and its footer at the
//  other: in the lazy containers that pin them, and in plain lists. Written from the public documentation of SwiftUI
//  (MIT) and what motu's Pins draws on iOS (ios-apps runs 52916160210 and 52920385358).

import Foundation
import OpenSwiftUICore

/// The coordinate spaces a pinned view is placed by: what its scroll view shows, clear of the bars, and its section.
private enum PinSpace: Hashable, Sendable {
    case scroll(ObjectIdentifier)
    case section
}

extension View {
    /// Makes this scroll view the one its pinned views are held by.
    func holdsPinnedViews(of host: ScrollHost) -> some View {
        coordinateSpace(name: PinSpace.scroll(ObjectIdentifier(host)))
    }

    /// Makes this the section whose end pushes its pinned views out.
    func pinnedSection() -> some View { coordinateSpace(name: PinSpace.section) }

    /// Holds a view at the edge its scroll view begins with (ends with, for a footer), as far as its section goes: up to
    /// `beyond` from the section's other end; or, not pushed at all, until the next section's is there, `untilNext` after
    /// this one's end, as a list's. Its touches are its own there, not those of the rows it is over.
    func pinned(_ isPinned: Bool = true, along axis: Axis, by host: ScrollHost?, atEnd: Bool = false, beyond: CGFloat = 0, untilNext: CGFloat? = nil) -> some View {
        let scroll = isPinned ? host?.along(axis).map { NamedCoordinateSpace.named(PinSpace.scroll(ObjectIdentifier($0))) } : nil
        return drawnOffset { proxy in
            let shift = PinnedShift(proxy, along: axis, by: scroll, atEnd: atEnd, beyond: beyond, untilNext: untilNext).value
            return CGSize(width: axis == .horizontal ? shift : 0, height: axis == .vertical ? shift : 0)
        }
        .zIndex(isPinned ? 1 : 0)
    }

    /// Shows what is behind a pinned view only while it is held away from its own place, `below` its section's start.
    func shownWhileHeld(below start: CGFloat) -> some View {
        drawnOpacity { $0.frame(in: .named(PinSpace.section)).minY > start + 0.01 ? 1 : 0 }
    }
}

/// How far a pinned view is from its own place.
private struct PinnedShift {
    var value: CGFloat = 0

    init(_ proxy: GeometryProxy, along axis: Axis, by scroll: NamedCoordinateSpace?, atEnd: Bool, beyond: CGFloat, untilNext: CGFloat?) {
        guard let scroll, let shown = proxy.bounds(of: scroll), let section = proxy.bounds(of: .named(PinSpace.section)) else { return }
        let length = axis == .vertical ? proxy.size.height : proxy.size.width
        if atEnd {
            let end = axis == .vertical ? shown.maxY : shown.maxX, first = axis == .vertical ? section.minY : section.minX
            value = min(0, max(end - length, min(0, first + beyond)))
        } else {
            let start = axis == .vertical ? shown.minY : shown.minX, last = axis == .vertical ? section.maxY : section.maxX
            let room = untilNext.map { last + $0 > start ? .infinity : 0 } ?? last - beyond - length
            value = max(0, min(start, max(0, room)))
        }
    }
}

/// A lazy container's sections, each with its pinned views: `line` lays out a section's parts and the sections, `rows`
/// what is in one between its header and its footer.
struct PinnedSections<Line: Layout, Content: View, Rows: View>: View {
    var axis: Axis
    var pinnedViews: PinnedScrollableViews
    var line: Line
    var spacing: CGFloat?
    var content: Content
    @ViewBuilder var rows: (SubviewsCollection) -> Rows

    var body: some View {
        Group(sections: content) { sections in
            LazyRows(axis: axis, find: { id in sections.firstIndex { $0.content.firstOffset(withID: id) != nil } }) {
                line {
                    ForEach(sections) { section in
                        PinnedSection(axis: axis, pinnedViews: pinnedViews, line: line, spacing: spacing ?? 0, section: section, rows: rows)
                    }
                }
            }
        }
    }
}

private struct PinnedSection<Line: Layout, Rows: View>: View {
    var axis: Axis
    var pinnedViews: PinnedScrollableViews
    var line: Line
    var spacing: CGFloat
    var section: SectionConfiguration
    var rows: (SubviewsCollection) -> Rows

    @Environment(\.scrollHost) private var host

    /// What the header and the footer take, which the other is not pushed over.
    @State private var header: CGFloat = 0
    @State private var footer: CGFloat = 0

    var body: some View {
        line {
            if !section.header.isEmpty {
                line { section.header }
                    .onGeometryChange(for: CGFloat.self, of: { [axis] in axis == .vertical ? $0.size.height : $0.size.width }) { header = $0 }
                    // It goes with the last row, before the footer.
                    .pinned(pinnedViews.contains(.sectionHeaders), along: axis, by: host, beyond: section.footer.isEmpty ? 0 : footer + spacing)
            }
            if !section.content.isEmpty { rows(section.content) }
            if !section.footer.isEmpty {
                line { section.footer }
                    .onGeometryChange(for: CGFloat.self, of: { [axis] in axis == .vertical ? $0.size.height : $0.size.width }) { footer = $0 }
                    .pinned(pinnedViews.contains(.sectionFooters), along: axis, by: host, atEnd: true, beyond: section.header.isEmpty ? 0 : header + spacing)
            }
        }
        .pinnedSection()
    }
}
