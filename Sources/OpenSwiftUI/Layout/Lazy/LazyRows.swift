//
//  LazyRows.swift
//  OpenSwiftUI
//
//  Status: WIP. What makes a lazy stack, a lazy grid and a list lazy off UIKit: the views past the end of the scroll view
//  are not made until they come near it; what they would take is estimated from those that are. A view once made stays.
//  Written from the public documentation of SwiftUI (MIT).

import Foundation
import OpenSwiftUICore

/// The views of `rows`, a layout, made along `axis` as they come near what its scroll view shows; all of them where
/// nothing scrolls along it.
struct LazyRows<Rows: View>: View {
    var axis: Axis
    var line: LazyLine? = nil
    /// How many are made at once at least: a line of a grid, before the next container's.
    var least = 1
    /// How far past what shows they are made, in lengths of it (the oracle, motu's Lazies, run 52074881285: a stack or a
    /// grid, one, so its rows appear a screen before they show; a list, only the rows that show).
    var ahead: CGFloat = 1
    /// Where the view with an identity is among them, if they do not say.
    var find: ((any Hashable) -> Int?)? = nil
    @ViewBuilder var rows: Rows

    @Environment(\.scrollHost) private var host

    var body: some View {
        if let scroll = host?.along(axis) {
            LazyRowsInScroll(axis: axis, line: line, least: least, ahead: ahead, find: find, scroll: scroll, rows: rows)
        } else {
            rows
        }
    }
}

/// How many views a line of a grid has: they are made together.
final class LazyLine {
    var count = 1
}

private struct LazyRowsInScroll<Rows: View>: View {
    var axis: Axis
    var line: LazyLine?
    var least: Int
    var ahead: CGFloat
    var find: ((any Hashable) -> Int?)?
    var scroll: ScrollHost
    var rows: Rows

    /// How many are asked for, how many that is of how many, and what one takes of the axis.
    @State private var limit = 1
    @State private var count = LazyCount()
    @State private var each: CGFloat = 0
    /// Whether its length counts what is not made yet, and those of the lazy containers in it theirs: before, a section
    /// is one row long to the list it is in.
    @State private var isSettled = false
    @State private var isWaiting = true
    @State private var window = LazyWindow()
    /// Where those made were last seen.
    @State private var seen = Seen()

    @Environment(\.lazyRegistry) private var registry

    private final class Seen { var measure: Measure? }

    /// The views made, where they are in the window.
    private struct Measure: Equatable, Sendable {
        var frame: CGRect
        var count: LazyCount
        var isWaiting: Bool
        var isSettled: Bool
    }

    private var asked: Int { scroll.beginsAtEnd ? .max : max(limit, least) }

    var body: some View {
        let _ = scroll.add(window)
        LazyExtent(axis: axis, rest: each * CGFloat(max(0, count.total - max(count.made, asked)))) {
            rows
                .modifier(LazyLimit(asked, window: window))
                .onPreferenceChange(LazyCountKey.self) { count = $0 }
                .onPreferenceChange(LazyUnsettledKey.self) { isWaiting = $0 }
                .transformPreference(LazyCountKey.self) { $0 = LazyCount() }
                .transformPreference(LazyUnsettledKey.self) { [isSettled] in $0 = $0 || !isSettled }
                .onGeometryChange(for: Measure.self, of: { [count, isWaiting, isSettled] in
                    Measure(frame: $0.frame(in: .global), count: count, isWaiting: isWaiting, isSettled: isSettled)
                }) {
                    seen.measure = $0
                    window.look = { look() }
                    window.find = find
                    window.make = { count in if count > limit { limit = count } }
                    window.isSettled = $0.isSettled && !$0.isWaiting && $0.count.limit == asked
                    look()
                    // What was asked for is found where it stays.
                    guard scroll.lazyWindows.allSatisfy(\.isSettled) else { return }
                    scroll.showWaiting()
                    registry?.showWaiting()
                }
        }
    }

    /// Makes more where what is made ends before what shows does.
    private func look() {
        guard let measure = seen.measure, !measure.isWaiting, measure.count.limit == asked else { return }
        let made = measure.count.made, total = measure.count.total
        let length = axis == .vertical ? measure.frame.height : measure.frame.width
        let mean = made > 0 ? length / CGFloat(made) : 0
        if made < total, abs(mean - each) > 0.01 { each = mean }
        if !isSettled { isSettled = true }
        guard made < total, !scroll.viewport.isEmpty else { return }
        let end = axis == .vertical ? measure.frame.maxY : measure.frame.maxX
        let shown = scroll.viewport
        let missing = (axis == .vertical ? shown.maxY + ahead * shown.height : shown.maxX + ahead * shown.width) - end
        // A line of a grid is made whole.
        let inLine = line?.count ?? 1
        guard missing > 0 || made % inLine != 0 else { return }
        let more = missing <= 0 ? 0 : mean > 0 ? max(1, Int(min((missing / mean).rounded(.up), 1e6))) : 1
        limit = min(total, (made + more + inLine - 1) / inLine * inLine)
    }
}

/// Whether a lazy container is not yet as long as all its views would be.
private struct LazyUnsettledKey: PreferenceKey {
    static var defaultValue: Bool { false }
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

/// The views made, and room after them for the others. They are offered nothing along the axis, whatever the container is:
/// each takes what it needs (todomvc-swiftui's rows in a ZStack, motu's ios-apps run 52938910073: two lines of text).
private struct LazyExtent: Layout {
    var axis: Axis
    var rest: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        var size = subviews.first?.sizeThatFits(along(proposal)) ?? .zero
        if axis == .vertical { size.height += rest } else { size.width += rest }
        return size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, anchor: .topLeading, proposal: along(proposal))
    }

    private func along(_ proposal: ProposedViewSize) -> ProposedViewSize {
        axis == .vertical ? ProposedViewSize(width: proposal.width, height: nil) : ProposedViewSize(width: nil, height: proposal.height)
    }
}

private struct LazyRegistryKey: EnvironmentKey {
    static var defaultValue: ScrollIDRegistry? { nil }
}

extension EnvironmentValues {
    /// What finds the views in the scroll view around by their identities.
    var lazyRegistry: ScrollIDRegistry? {
        get { self[LazyRegistryKey.self] }
        set { self[LazyRegistryKey.self] = newValue }
    }
}
