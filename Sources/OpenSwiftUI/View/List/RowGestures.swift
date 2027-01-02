//
//  RowGestures.swift
//  OpenSwiftUI
//
//  Written from the public interface and documentation of SwiftUI (MIT).
//  Status: OpenSwiftUI addition for platforms without UICollectionView. What a finger does with a list's rows
//  besides scrolling: across one, it shows its swipe actions; on one's handle, in edit mode, or once held on it, it moves it. The
//  scroll view around the rows has the finger first, and hands it over here.

@_spi(ForOpenSwiftUIOnly)
@_spi(Headless) import OpenSwiftUICore
import Foundation

// MARK: - RowGestures

/// The rows of a list a finger can take hold of.
final class RowGestures {
    final class Row {
        /// In the window.
        var frame: CGRect = .null
        /// Whether a finger that goes `dx` across it moves it.
        var takes: (_ dx: CGFloat) -> Bool = { _ in false }
        var slid: (_ dx: CGFloat) -> Void = { _ in }
        var slidTo: (_ dx: CGFloat, _ velocity: CGFloat) -> Void = { _, _ in }
        var close: () -> Void = {}

        /// Its place among the rows of one `ForEach`, and what moves it there.
        var move: MoveInteraction?
        var offset: Int?
        /// Its list is being edited: it has a handle at its end.
        var hasHandle = false
        /// Where it is drawn while a row is moved, from its own place.
        var shift: (_ dy: CGFloat, _ isHeld: Bool) -> Void = { _, _ in }

        static var handleWidth: CGFloat { 56 }
    }

    private struct Weak { weak var row: Row? }

    private var rows: [Weak] = []
    private weak var open: Row?
    private var held: Row?
    /// The row a finger was held on, and has not left.
    private weak var lifted: Row?
    /// A row is being carried: where the rows are is where they were, not where they make room.
    private(set) var isMoving = false
    private var target: Int?

    func add(_ row: Row) {
        rows.removeAll { $0.row == nil }
        if !rows.contains(where: { $0.row === row }) { rows.append(Weak(row: row)) }
    }

    /// Whether a finger that goes sideways from `point` moves a row, or closes the open one.
    func takes(_ translation: CGSize, at point: CGPoint) -> Bool {
        if lifted != nil || open != nil { return true }
        guard let row = rows.lazy.compactMap(\.row).first(where: { $0.frame.contains(point) }) else { return false }
        return row.takes(translation.width) || row.hasHandle && row.move?.onMove != nil && row.frame.maxX - point.x < Row.handleWidth
    }

    /// A finger that came down at `point` has gone by `translation`: true when a row takes it.
    func begin(at point: CGPoint, by translation: CGSize) -> Bool {
        if let lifted {
            (held, isMoving) = (lifted, true)
            return true
        }
        let row = rows.lazy.compactMap(\.row).first { $0.frame.contains(point) }
        if let open, open !== row { closeOpen() }
        guard let row else { return false }
        if row.hasHandle, row.move?.onMove != nil, row.frame.maxX - point.x < Row.handleWidth {
            (held, isMoving) = (row, true)
            return true
        }
        guard abs(translation.width) > abs(translation.height), row.takes(translation.width) else { return false }
        (held, isMoving) = (row, false)
        opened(row)
        return true
    }

    func moved(by translation: CGSize) {
        guard let held else { return }
        if isMoving { carry(held, by: translation.height) } else { held.slid(translation.width) }
    }

    func ended(by translation: CGSize, velocity: CGSize) {
        guard let row = held else { return }
        held = nil
        lifted = nil
        guard isMoving else { return row.slidTo(translation.width, velocity.width) }
        isMoving = false
        let to = target
        target = nil
        for other in siblings(of: row) { other.shift(0, false) }
        row.shift(0, false)
        guard let move = row.move, let from = row.offset, let to, to != from else { return }
        move.move(to: to)
    }

    /// The finger waited on the row, and is `translation` from where it came down.
    func lift(_ row: Row, to translation: CGSize) {
        if lifted == nil, held == nil {
            closeOpen()
            lifted = row
            row.shift(0, true)
        }
        guard lifted === row, translation != .zero else { return }
        (held, isMoving) = (row, true)
        carry(row, by: translation.height)
    }

    func putDown(at translation: CGSize) {
        guard let row = lifted else { return }
        if held === row { return ended(by: translation, velocity: .zero) }
        lifted = nil
        row.shift(0, false)
    }

    /// The row whose actions are shown.
    func opened(_ row: Row) {
        if open !== row { closeOpen() }
        open = row
    }

    func closeOpen() {
        open?.close()
        open = nil
    }

    private func siblings(of row: Row) -> [Row] {
        rows.compactMap(\.row).filter { $0 !== row && $0.move?.contentID == row.move?.contentID && $0.offset != nil }
    }

    /// The row held goes with the finger; those it has passed the middle of make room for it.
    private func carry(_ row: Row, by dy: CGFloat) {
        guard let from = row.offset else { return }
        row.shift(dy, true)
        let middle = row.frame.midY + dy
        var to = from
        for other in siblings(of: row) {
            guard let place = other.offset else { continue }
            if place > from, middle > other.frame.midY {
                to = max(to, place)
                other.shift(-row.frame.height, false)
            } else if place < from, middle < other.frame.midY {
                to = min(to, place)
                other.shift(row.frame.height, false)
            } else {
                other.shift(0, false)
            }
        }
        target = to
    }
}

// MARK: - Swipe actions

/// The actions at one side of a row.
struct RowActions {
    var edge: HorizontalEdge
    var allowsFullSwipe: Bool
    var content: AnyView
}

struct RowActionsTraitKey: _ViewTraitKey {
    static var defaultValue: [RowActions] { [] }
}

@available(OpenSwiftUI_v3_0, *)
extension View {
    /// Adds custom swipe actions to a row in a list.
    nonisolated public func swipeActions<T>(
        edge: HorizontalEdge = .trailing,
        allowsFullSwipe: Bool = true,
        @ViewBuilder content: () -> T
    ) -> some View where T: View {
        let actions = RowActions(edge: edge, allowsFullSwipe: allowsFullSwipe, content: AnyView(content()))
        return transformTrait(RowActionsTraitKey.self) { $0.insert(actions, at: 0) }
    }
}

/// A row that goes with a finger across it, and shows its actions where it was: the first one said is at the row's
/// side. A row that can be deleted and has no actions of its own there has "Delete" at its end, as documented.
struct RowSwipe: ViewModifier {
    var row: RowGestures.Row
    var actions: [RowActions]
    var deletion: DeleteInteraction?
    var isEnabled: Bool

    @Environment(\.scrollReveal) private var list
    @Environment(\.tintColor) private var tint

    @State private var offset: CGFloat = 0
    @State private var size: CGSize = .zero
    @State private var buttons = RowActionButtons()

    /// Past this share of the row's width, a swipe lifted does the first action.
    static var fullShare: CGFloat { 0.55 }

    func body(content: Content) -> some View {
        configure()
        return content
            .overlay {
                // While its actions are shown a touch on the row puts them away.
                if offset != 0 {
                    Color.clear.contentShape(Rectangle())
                        .onTapGesture { list?.rows.closeOpen() }
                        .accessibilityHidden(true)
                }
            }
            .offset(x: offset)
            .background {
                if offset != 0 {
                    let edge: HorizontalEdge = offset > 0 ? .leading : .trailing
                    RowActionsLayout(shown: abs(offset), edge: edge, isFull: isFull(offset), buttons: buttons) {
                        drawn(at: edge)
                            .buttonStyle(RowActionStyle(buttons: buttons, listTint: tint, isTall: size.height >= RowActionMetrics.tall))
                            .environment(\.isInListRow, false)
                    }
                    .onPreferenceChange(RowActionButtonsKey.self) { buttons.all = $0 }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: edge == .leading ? .leading : .trailing)
                    .environment(\.afterButtonAction, DismissAction { list?.rows.closeOpen() })
                }
            }
            .onGeometryChange(for: CGSize.self, of: { $0.size }) { size = $0 }
    }

    private func shown(at edge: HorizontalEdge) -> [RowActions] {
        let own = actions.filter { $0.edge == edge }
        guard own.isEmpty, edge == .trailing, let deletion, deletion.onDelete != nil else { return own }
        return [RowActions(edge: .trailing, allowsFullSwipe: true, content: AnyView(
            Button("Delete", role: .destructive) { withAnimation { deletion.delete() } }
        ))]
    }

    private func drawn(at edge: HorizontalEdge) -> some View {
        ForEach(Array(shown(at: edge).enumerated()), id: \.offset) { $0.element.content }
    }

    private func isFull(_ offset: CGFloat) -> Bool {
        let actions = shown(at: offset > 0 ? .leading : .trailing)
        return actions.first?.allowsFullSwipe == true && size.width > 0 && abs(offset) > max(Self.fullShare * size.width, _HeadlessLook.pick(0, glass: buttons.width + RowActionMetrics.width / 2))
    }

    /// The row's width of actions at rest: known once they are drawn.
    private func configure() {
        row.takes = { dx in isEnabled && (offset != 0 || !shown(at: dx > 0 ? .leading : .trailing).isEmpty) }
        row.slid = { dx in
            var to = (buttons.start ?? offset) + dx
            if buttons.start == nil { buttons.start = offset }
            let edge: HorizontalEdge = to > 0 ? .leading : .trailing
            let actions = shown(at: edge)
            if actions.isEmpty {
                to = 0
            } else if actions.first?.allowsFullSwipe != true, buttons.width > 0, abs(to) > buttons.width {
                // Past its actions it follows less and less.
                let past = abs(to) - buttons.width
                to = (to < 0 ? -1 : 1) * (buttons.width + past / (1 + past / 60) / 2)
            }
            if (to > 0) != (offset > 0) || offset == 0 { buttons.all = [] }
            offset = to
        }
        row.slidTo = { _, velocity in
            buttons.start = nil
            guard offset != 0 else { return }
            if isFull(offset), let first = buttons.all.first {
                withAnimation(RowActionMetrics.animation) { offset = (offset < 0 ? -1 : 1) * size.width }
                first.trigger()
                // A row that stays comes back.
                let back = { withAnimation(RowActionMetrics.animation) { offset = 0 } }
                #if os(WASI)
                WASIMainQueue.asyncAfter(0.35, back)
                #else
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: back)
                #endif
                return
            }
            let there = offset + velocity * 0.1
            let stays = there * offset > 0 && abs(there) > min(buttons.width / 2, _HeadlessLook.pick(.infinity, glass: RowActionMetrics.width))
            withAnimation(RowActionMetrics.animation) { offset = stays ? (offset < 0 ? -1 : 1) * buttons.width : 0 }
            if !stays { list?.rows.closeOpen() }
        }
        row.close = { withAnimation(RowActionMetrics.animation) { offset = 0 } }
    }
}

enum RowActionMetrics {
    static var width: CGFloat { 74 }
    static var tall: CGFloat { 91 }
    static var animation: Animation { .spring(response: 0.35, dampingFraction: 1) }
}

/// What is drawn of a row's actions, for the finger that shows them.
final class RowActionButtons {
    final class One: Equatable {
        var trigger: () -> Void = {}

        static func == (lhs: One, rhs: One) -> Bool { lhs === rhs }
    }

    var all: [One] = []
    /// All of them at rest.
    var width: CGFloat = 0
    var start: CGFloat?
}

/// Tells the row which buttons its actions are, in order.
private struct RowActionButtonsKey: PreferenceKey {
    static var defaultValue: [RowActionButtons.One] { [] }

    static func reduce(value: inout [RowActionButtons.One], nextValue: () -> [RowActionButtons.One]) {
        value += nextValue()
    }
}

/// An action: its label in white on its colour, as tall as the row. Grey, or red when it destroys, unless it has a tint
/// of its own.
private struct RowActionStyle: PrimitiveButtonStyle {
    var buttons: RowActionButtons
    var listTint: Color?
    var isTall: Bool

    func makeBody(configuration: Configuration) -> some View {
        Action(configuration: configuration, buttons: buttons, listTint: listTint, isTall: isTall)
    }

    private struct Action: View {
        var configuration: PrimitiveButtonStyleConfiguration
        var buttons: RowActionButtons
        var listTint: Color?
        var isTall: Bool

        @State private var one = RowActionButtons.One()
        @Environment(\.tintColor) private var tint
        @Environment(\.afterButtonAction) private var afterAction

        var body: some View {
            one.trigger = configuration.trigger
            return configuration.label
                .labelStyle(RowActionLabelStyle(isTall: isTall))
                .font(_HeadlessLook.pick(.system(size: 15), glass: .system(size: 13, weight: .medium)))
                .foregroundStyle(.white)
                .lineLimit(1)
                .padding(.horizontal, _HeadlessLook.pick(6, glass: 14))
                .fixedSize(horizontal: true, vertical: false)
                .frame(minWidth: _HeadlessLook.pick(RowActionMetrics.width, glass: 0), maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .onTapGesture {
                    configuration.trigger()
                    afterAction?()
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
                .accessibilityAction {
                    configuration.trigger()
                    afterAction?()
                }
                // (iOS 26: a capsule, 4 from the row's top and end.)
                .background { if _HeadlessLook.isGlass { Capsule(style: .continuous).fill(color) } else { color } }
                .preference(key: RowActionButtonsKey.self, value: [one])
        }

        private var color: Color {
            if let tint, tint != listTint { return tint }
            return configuration.role == .destructive ? .red : Color(red: 199 / 255, green: 199 / 255, blue: 204 / 255)
        }
    }
}

/// An action's icon alone, its title under it in a tall row.
private struct RowActionLabelStyle: LabelStyle {
    var isTall: Bool

    func makeBody(configuration: Configuration) -> some View {
        if _HeadlessLook.isGlass {
            HStack(spacing: 4) {
                configuration.icon.symbolVariant(.fill).accessibilityHidden(true)
                configuration.title
            }
        } else if isTall {
            VStack(spacing: 4) {
                configuration.icon.symbolVariant(.fill).font(.system(size: 19)).accessibilityHidden(true)
                configuration.title
            }
        } else {
            Label(configuration).labelStyle(.iconOnly).symbolVariant(.fill).font(.system(size: 19))
        }
    }
}

/// A row's actions side by side, the first at the row's side, as wide as what is shown of them; past their own width
/// they share the rest, and once lifting would do the first, it has it all.
private struct RowActionsLayout: Layout {
    var shown: CGFloat
    var edge: HorizontalEdge
    var isFull: Bool
    var buttons: RowActionButtons

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: shown, height: proposal.height ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let widths = subviews.map { $0.sizeThatFits(ProposedViewSize(width: nil, height: bounds.height)).width }
        let total = widths.reduce(0, +)
        guard total > 0 else { return }
        if _HeadlessLook.isGlass { return placeGlass(subviews, widths: widths, in: bounds) }
        buttons.width = total
        // From the row outward: the last action is next to it.
        var gone: CGFloat = 0
        for index in subviews.indices.reversed() {
            let share = shown / total * widths[index]
            let start = isFull && index == 0 ? 0 : gone
            let width = isFull && index == 0 ? shown : max(share, widths[index])
            let x = edge == .trailing ? bounds.minX + start : bounds.maxX - start - width
            subviews[index].place(at: CGPoint(x: x, y: bounds.minY), proposal: ProposedViewSize(width: width, height: bounds.height))
            gone += share
        }
    }

    /// iOS 26's: each as wide as the widest, 10⅓ from the row, from each other and from the list's card (TwentySix, ios-apps-26 run 53280030438:
    /// 87 by 44 in a row of 52).
    private func placeGlass(_ subviews: Subviews, widths: [CGFloat], in bounds: CGRect) {
        let gap: CGFloat = 10 + 1.0 / 3, top: CGFloat = 4, count = CGFloat(widths.count), own = widths.max() ?? 0
        buttons.width = count * (own + gap) + gap
        let width = max(0, (shown - gap) / count - gap)
        for (index, subview) in subviews.enumerated() {
            let isFirst = index == 0
            let wide = isFull && isFirst ? max(0, shown - 2 * gap) : width
            let outer = gap + CGFloat(index) * (width + gap)
            let x = edge == .trailing ? bounds.maxX - outer - wide : bounds.minX + outer
            let isSeen = (!isFull || isFirst) && width > own / 3
            subview.place(at: CGPoint(x: isSeen ? x : x + 10000, y: bounds.minY + top), proposal: ProposedViewSize(width: max(wide, 1), height: max(0, bounds.height - 2 * top)))
        }
    }
}

// MARK: - RowHold

/// A row a finger can take hold of, when it has actions, can be deleted or moved.
struct RowHold: ViewModifier {
    var row: RowGestures.Row
    var actions: [RowActions]
    var deletion: DeleteInteraction?
    var movement: MoveInteraction?
    var isEditing: Bool
    var hasMenu: Bool

    func body(content: Content) -> some View {
        // Whether it is so does not change with the edit mode: the row stays the same view.
        if actions.isEmpty, deletion?.onDelete == nil, movement?.onMove == nil {
            content
        } else {
            content
                .modifier(RowSwipe(row: row, actions: actions, deletion: deletion, isEnabled: !isEditing))
                .modifier(RowCarried(row: row, movement: movement, isEditing: isEditing, hasMenu: hasMenu))
        }
    }
}

/// A row held by its handle, or lifted by a finger that waits on it (motu's Files on iOS, ios-apps run 52195068758), goes with the finger, over the others, which make room.
private struct RowCarried: ViewModifier {
    var row: RowGestures.Row
    var movement: MoveInteraction?
    var isEditing: Bool
    /// What a finger held on it opens instead.
    var hasMenu: Bool

    @Environment(\.scrollReveal) private var list
    @State private var shift: CGFloat = 0
    @State private var isHeld = false

    func body(content: Content) -> some View {
        row.move = movement
        row.offset = movement?.sourceOffsets.first
        row.hasHandle = isEditing
        row.shift = { dy, held in
            if held {
                (shift, isHeld) = (dy, true)
            } else if shift != dy || isHeld {
                withAnimation(isHeld ? nil : RowActionMetrics.animation) { shift = dy }
                isHeld = false
            }
        }
        return content
            .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) {
                if list?.rows.isMoving != true { row.frame = $0 }
                list?.rows.add(row)
            }
            .shadow(color: .black.opacity(isHeld ? 0.2 : 0), radius: isHeld ? 8 : 0)
            .offset(y: shift)
            .zIndex(isHeld ? 1 : 0)
            .highPriorityGesture(
                LongPressGesture(minimumDuration: 0.5).sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .global))
                    .onChanged { [list, row] in
                        guard case let .second(true, drag) = $0 else { return }
                        list?.rows.lift(row, to: drag?.translation ?? .zero)
                    }
                    .onEnded { [list] in
                        guard case let .second(true, drag) = $0 else { return }
                        list?.rows.putDown(at: drag?.translation ?? .zero)
                    },
                including: !isEditing && !hasMenu && movement?.onMove != nil ? .all : .subviews
            )
    }
}
