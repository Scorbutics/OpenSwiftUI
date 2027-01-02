//
//  GlassBars.swift
//  OpenSwiftUI
//
//  The bars of iOS 26, which float over what they belong to: where they are and how large, as motu's TwentySix recorded them
//  (ios-apps-26 runs 53251533664 and 53256070733: iOS 26.5, an iPhone 17 Pro, 402 points wide).
//  Status: WIP: a tab bar does not make itself small; a title too wide for the middle of a bar is beside the leading items.

#if !canImport(Darwin)
public import Foundation
@_spi(Headless) public import OpenSwiftUICore

enum GlassBar {
    /// A capsule's height in a navigation bar, and its item's: 4 more around it.
    static let height: CGFloat = 44
    static let itemHeight: CGFloat = 36
    static let around: CGFloat = 4
    /// Between two capsules, and between two items of one.
    static let spacing: CGFloat = 12
    static let itemSpacing: CGFloat = 16
    /// From the bar's edges.
    static let margin: CGFloat = 16
    /// A text's room at each side, alone in its capsule, and with others in one.
    static let side: CGFloat = 12
    static let innerSide: CGFloat = 7
    /// The bottom toolbar's capsules, 28 from the screen's sides and from its end: 48 high, 5 around an item.
    static let bottomHeight: CGFloat = 48
    static let bottomAround: CGFloat = 5
    static let bottomMargin: CGFloat = 28
    /// What the toolbar takes of the page over the bottom safe area, and how far it is into that.
    static let bottomRoom: CGFloat = 52
    static let bottomOverlap: CGFloat = 6
}

/// The colour a prominent button in a bar gives the glass behind it, which it has alone.
struct GlassBarTintKey: PreferenceKey {
    static var defaultValue: Color? { nil }
    static func reduce(value: inout Color?, nextValue: () -> Color?) { value = value ?? nextValue() }
}

/// Items of a bar side by side, those next to each other on one piece of glass.
struct GlassBarItems: View {
    var items: [NavigationBarItems.Item]
    var isBottom = false

    /// The items that fill their glass with a colour, and those that show nothing (a `Spacer`).
    @State private var tints: [Int: Color] = [:]
    @State private var empty: Set<Int> = []
    @Environment(\.layoutDirection) private var layoutDirection

    private struct Run: Identifiable {
        var id: Int
        var items: [Int]
        var hasGlass = true
    }

    private var runs: [Run] {
        var runs: [Run] = [], isOpen = false
        for (index, item) in items.enumerated() {
            if item.options.contains(.isFixedSpace) || item.options.contains(.isSearchField) { isOpen = false; continue }
            if item.options.contains(.isFlexibleSpace) || empty.contains(index) {
                runs.append(Run(id: index, items: [index], hasGlass: false))
                isOpen = false
            } else if item.options.contains(.hasNoBackground) || tints[index] != nil || item.isEmphasized {
                runs.append(Run(id: index, items: [index], hasGlass: !item.options.contains(.hasNoBackground)))
                isOpen = false
            } else if isOpen {
                runs[runs.count - 1].items.append(index)
            } else {
                runs.append(Run(id: index, items: [index]))
                isOpen = true
            }
        }
        return runs
    }

    var body: some View {
        Group {
            if isBottom { HStack(spacing: GlassBar.spacing) { shown } } else { GlassRow(spacing: GlassBar.spacing) { shown } }
        }
        .imageScale(.large)
    }

    private var shown: some View {
            ForEach(runs) { run in
                let tint = tints[run.id] ?? (items.indices.contains(run.id) && items[run.id].isEmphasized ? Color.accentColor : nil)
                Group {
                    if isBottom { HStack(spacing: GlassBar.itemSpacing) { shown(run, isTinted: tint != nil) } }
                    else { GlassRow(spacing: GlassBar.itemSpacing) { shown(run, isTinted: tint != nil) } }
                }
                .padding(run.hasGlass ? isBottom ? GlassBar.bottomAround : GlassBar.around : 0)
                .background { if run.hasGlass { GlassFill(glass: .regular.tint(tint), shape: Capsule(style: .continuous)) } }
            }
    }

    private func shown(_ run: Run, isTinted: Bool) -> some View {
        ForEach(run.items, id: \.self) { index in
            item(index, isAlone: run.items.count == 1, isTinted: isTinted)
        }
    }

    private func item(_ index: Int, isAlone: Bool, isTinted: Bool) -> some View {
        SpacerTold { items[index].view }
            .environment(\.layoutDirection, layoutDirection)
            .environment(\.barItemPlace, .glass(isAlone: isAlone, isBottom: isBottom))
            .environment(\.isOnTintedGlass, isTinted)
            .onPreferenceChange(GlassBarTintKey.self) { if tints[index] != $0 { tints[index] = $0 } }
            .transformPreference(GlassBarTintKey.self) { $0 = nil }
            .onGeometryChange(for: Bool.self, of: { $0.size.width == 0 || $0.size.height == 0 }) { isEmpty in
                if isEmpty { empty.insert(index) } else { empty.remove(index) }
            }
    }
}

private struct IsInGlassBarKey: EnvironmentKey { static var defaultValue: Bool { false } }

private struct IsOnTintedGlassKey: EnvironmentKey { static var defaultValue: Bool { false } }

extension EnvironmentValues {
    /// Whether the view is in the middle of a bar of glass.
    var isInGlassBar: Bool {
        get { self[IsInGlassBarKey.self] }
        set { self[IsInGlassBarKey.self] = newValue }
    }

    /// Whether the view is on glass of a strong colour, where a button's label is white.
    var isOnTintedGlass: Bool {
        get { self[IsOnTintedGlassKey.self] }
        set { self[IsOnTintedGlassKey.self] = newValue }
    }

    /// The colour of a button's label in a bar of glass: the text's, unless the app asked for one.
    var glassBarLabel: Color? {
        guard case .glass? = barItemPlace else { return nil }
        return isOnTintedGlass ? .white : tint == nil ? .primary : nil
    }
}

/// A `.confirm` button's words in a bar are semibold.
struct GlassConfirm: ViewModifier {
    var isOn: Bool
    @Environment(\.barItemPlace) private var place

    func body(content: Content) -> some View {
        if isOn, case .glass? = place { content.fontWeight(.semibold) } else { content }
    }
}

/// A `Spacer` among a toolbar's items, which are in no stack of its own, is no higher than one in a row: it has no height.
private struct SpacerTold: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let view = subviews.first else { return .zero }
        var size = view.sizeThatFits(proposal)
        let least = view.sizeThatFits(.zero)
        if least.width <= 10, least.height <= 10, view.sizeThatFits(.infinity).width == .infinity { size.height = 0 }
        return size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for view in subviews { view.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size)) }
    }
}

/// Items side by side, each as wide as it asks for; where there is no room for that, the last ones are narrower.
struct GlassRow: Layout {
    var spacing: CGFloat

    private func widths(_ proposal: ProposedViewSize, _ subviews: Subviews) -> [CGFloat] {
        var widths = subviews.map { $0.sizeThatFits(ProposedViewSize(width: nil, height: proposal.height)).width }
        guard let room = proposal.width, room.isFinite else { return widths }
        var over = widths.reduce(0, +) + spacing * CGFloat(max(0, widths.count - 1)) - room
        for i in widths.indices.reversed() where over > 0.01 {
            let width = subviews[i].sizeThatFits(ProposedViewSize(width: max(0, widths[i] - over), height: proposal.height)).width
            over -= widths[i] - width
            widths[i] = width
        }
        return widths
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let widths = widths(proposal, subviews)
        let height = zip(subviews, widths).map { $0.sizeThatFits(ProposedViewSize(width: $1, height: proposal.height)).height }.max() ?? 0
        return CGSize(width: widths.reduce(0, +) + spacing * CGFloat(max(0, widths.count - 1)), height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        for (subview, width) in zip(subviews, widths(ProposedViewSize(width: bounds.width, height: proposal.height), subviews)) {
            subview.place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading, proposal: ProposedViewSize(width: width, height: proposal.height))
            x += width + spacing
        }
    }
}

/// What is in the middle of a bar: there, or beside the leading items where there is no room for it.
struct GlassBarLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: proposal.width ?? 0, height: GlassBar.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 3 else { return }
        let inner = bounds.insetBy(dx: GlassBar.margin, dy: 0)
        let trailing = subviews[2].sizeThatFits(ProposedViewSize(width: inner.width, height: inner.height))
        let leading = subviews[0].sizeThatFits(ProposedViewSize(width: max(0, inner.width - trailing.width - (trailing.width > 0 ? GlassBar.spacing : 0)), height: inner.height))
        subviews[0].place(at: CGPoint(x: inner.minX, y: inner.midY), anchor: .leading, proposal: ProposedViewSize(leading))
        subviews[2].place(at: CGPoint(x: inner.maxX, y: inner.midY), anchor: .trailing, proposal: ProposedViewSize(trailing))
        let start = inner.minX + (leading.width > 0 ? leading.width + GlassBar.spacing : 0)
        let end = inner.maxX - (trailing.width > 0 ? trailing.width + GlassBar.spacing : 0)
        let title = subviews[1].sizeThatFits(ProposedViewSize(width: max(0, end - start), height: inner.height))
        let middle = bounds.midX - title.width / 2
        let x = middle >= start && middle + title.width <= end ? middle : start
        subviews[1].place(at: CGPoint(x: x, y: inner.midY), anchor: .leading, proposal: ProposedViewSize(width: max(0, end - start), height: inner.height))
    }
}

/// The back button: a chevron on a disc of glass.
struct GlassBackButton: View {
    var back: NavigationBack

    var body: some View {
        Button(action: { back.action() }) {
            Image(systemName: "chevron.backward").font(.system(size: 17, weight: .medium)).imageScale(.large)
                .frame(width: GlassBar.height, height: GlassBar.height)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .background { GlassFill(shape: Circle()) }
        .accessibilityLabel(back.title ?? Text("Back"))
    }
}

/// What a bar of glass does to what goes under it: it is blurred, and fades into the colours around it.
struct GlassEdge: View {
    var edge: VerticalEdge

    var body: some View {
        let isTop = edge == .top
        BackdropView(effect: BackdropEffect(color: .clear, filters: [.blur(BlurStyle(radius: 16, isOpaque: true))]))
            .mask(LinearGradient(
                stops: [.init(color: .black.opacity(0.8), location: 0), .init(color: .black.opacity(0.65), location: 0.6), .init(color: .clear, location: 1)],
                startPoint: isTop ? .top : .bottom, endPoint: isTop ? .bottom : .top
            ))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// The bottom toolbar, and the search field where the page has one.
struct GlassBottomBar: View {
    var items: [NavigationBarItems.Item]
    var search: NavigationSearchField?
    var searching: NavigationSearching?

    var body: some View {
        let isOn = searching?.isOn == true
        let at = items.firstIndex { $0.options.contains(.isSearchField) } ?? items.count
        HStack(spacing: GlassBar.spacing) {
            if !isOn, at > 0 { GlassBarItems(items: Array(items[..<at]), isBottom: true) }
            if let search {
                GlassSearchField(field: search, searching: searching)
                if isOn {
                    Button { searching?.cancel() } label: {
                        Image(systemName: "xmark").font(.system(size: 17, weight: .medium)).imageScale(.large)
                            .frame(width: GlassBar.bottomHeight, height: GlassBar.bottomHeight)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .background { GlassFill(shape: Circle()) }
                    .accessibilityLabel(Text("close"))
                }
            }
            if !isOn, at < items.count { GlassBarItems(items: Array(items[at...]), isBottom: true) }
        }
        .padding(.horizontal, isOn ? 12 : GlassBar.bottomMargin)
        .frame(maxWidth: .infinity)
        .frame(height: GlassBar.bottomHeight)
    }
}

/// A search field on glass, 48 high: its magnifying glass 18 in, its text 46½.
struct GlassSearchField: View {
    var field: NavigationSearchField
    var searching: NavigationSearching?

    var body: some View {
        let prompt = field.prompt ?? Text("Search")
        let isEditing = searching?.isEditing ?? .constant(false)
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(.system(size: 17, weight: .medium)).accessibilityHidden(true)
            HStack(spacing: 0) {
                if !field.text.isEmpty { Text(verbatim: field.text) }
                if isEditing.wrappedValue { HeadlessCaret() }
                if field.text.isEmpty { prompt.foregroundStyle(.secondary) }
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            if !field.text.isEmpty {
                Button { field.binding.wrappedValue = "" } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(Text("Clear text"))
            }
        }
        .padding(.horizontal, 18)
        .frame(height: GlassBar.bottomHeight)
        .background { GlassFill(shape: Capsule(style: .continuous)) }
        .contentShape(Capsule())
        .contentShape(.accessibility, Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(prompt)
        .accessibilityValue(field.text.isEmpty ? prompt : Text(verbatim: field.text))
        .accessibilityAddTraits(.isSearchField)
        .headlessTextInput(field.edit)
        .modifier(HeadlessEditing(text: field.binding, isEditing: isEditing, submit: field.submit))
        .transformEnvironment(\.textInputTraits) {
            $0.submitLabel = .search
            $0.submitsText = true
        }
    }
}

/// The places of a tab bar's items: as wide as the widest needs, 94 at least, 8 over each other, on one capsule 62 high in
/// the middle of the bar; narrower where they have no room, 21 from the screen's sides (76 wide, four beside a search).
struct GlassTabs<Cell: View>: View {
    var count: Int
    var selected: Int
    var width: CGFloat
    /// Whether its items share all its room, none over another.
    var isWide = false
    @ViewBuilder var cell: (Int) -> Cell

    /// The titles' widths.
    @State private var titles: [Int: CGFloat] = [:]

    static var height: CGFloat { 62 }
    static var margin: CGFloat { 21 }
    static var itemHeight: CGFloat { 54 }
    static var overlap: CGFloat { 8 }

    var body: some View {
        let n = CGFloat(max(count, 1))
        let most = (width - 2 * GlassBar.around + Self.overlap * (n - 1)) / n
        let cellWidth = min(max(94, (titles.values.max() ?? 0) + 40), most)
        let (widths, overlap) = widths(equal: cellWidth, most: most)
        HStack(spacing: -overlap) {
            ForEach(0 ..< count, id: \.self) { index in
                cell(index)
                    .onPreferenceChange(GlassTabTitleKey.self) { if titles[index] != $0 { titles[index] = $0 } }
                    .frame(width: widths[index], height: Self.itemHeight)
                    .background { if index == selected { Capsule(style: .continuous).fill(Color.primary.opacity(0.07)) } }
            }
        }
        .padding(GlassBar.around)
        .background { GlassFill(shape: Capsule(style: .continuous)) }
    }

    /// Each as wide as the others, or, where a title needs more than that, as its own needs, 74 at least, and further over each
    /// other until all are in (SqwizzeyFlow's five, ios-apps-26 run 53273717246: 74, 74, 81, 97 and 88, each 15½ over the next).
    private func widths(equal: CGFloat, most: CGFloat) -> ([CGFloat], CGFloat) {
        // (Two have 176 each; music-apple-app's four have no such room, and are over each other as they are anywhere.)
        let share = (width - 2 * GlassBar.around) / CGFloat(max(count, 1))
        if isWide, share >= equal { return (Array(repeating: share, count: count), 0) }
        guard count > 1, (titles.values.max() ?? 0) + 33 > most else { return (Array(repeating: equal, count: count), Self.overlap) }
        let widths = (0 ..< count).map { max(74, (titles[$0] ?? 0) + 33) }
        return (widths, max(Self.overlap, (widths.reduce(0, +) - (width - 2 * GlassBar.around)) / CGFloat(count - 1)))
    }
}

struct GlassTabTitleKey: PreferenceKey {
    static var defaultValue: CGFloat { 0 }
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}
#endif
