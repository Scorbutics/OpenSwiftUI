//
//  HeadlessMenu.swift
//  OpenSwiftUI
//
//  Status: WIP. A menu opened, off Apple platforms, where there is no platform menu to hand it to: a card
//  of rows over the window, beside the control that opens it. What it does is as documented (a button's row
//  acts and closes the menu, a picker's marks the selected option, a section is set apart, a menu in a
//  menu opens in it, a touch outside closes it). Its card, rows, gaps and icons are where motu's recording of
//  Harbour has them (ios-apps run 51474481705: a menu of a navigation bar, two sections, icons, nothing marked).
//  Not measured: marks, headers, a menu in a menu, one whose control is not in a bar.

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Private) @_spi(ForOpenSwiftUIOnly)
@_spi(Headless) import OpenSwiftUICore

// MARK: - HeadlessMenu

/// The control that opens a menu, or, in an open menu, the row that opens a menu in it.
struct HeadlessMenu<Label: View, Content: View>: View {
    var label: Label
    var content: Content
    var primaryAction: (() -> Void)?

    @Environment(\.openMenu)
    private var openMenu

    @State
    private var isPresented = false

    var body: some View {
        if openMenu != nil {
            Submenu(label: label, content: content)
        } else {
            Button(action: primaryAction ?? { isPresented = true }) { label }
                .opensMenu(isPresented: $isPresented, isAroundLabel: true) { content }
                .modifier(NavigationBarMenuButton(isIcon: isNavigationBarIcon(Label.self)))
        }
    }
}

/// In a bar, the menu's button has a button's room (GoCycling's "Date ↓", motu's Bars' gear), and is as tall as the bar
/// where its label is a `Label`. The outer room is taken outside the button, whose whole frame the menu hangs from.
private struct NavigationBarMenuButton: ViewModifier {
    var isIcon: Bool

    @Environment(\.barItemPlace)
    private var place

    func body(content: Content) -> some View {
        if place != nil, isIcon {
            content.buttonStyle(BarStyle()).modifier(NavigationBarButtonMargin(isIcon: true))
        } else {
            content
        }
    }

    private struct BarStyle: ButtonStyle {
        @Environment(\.glassBarLabel) private var glassBarLabel

        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .foregroundStyle(glassBarLabel.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.tint))
                .opacity(configuration.isPressed ? 0.2 : 1)
                .modifier(NavigationBarButtonRoom(isIcon: true))
        }
    }
}

/// A button's label with an icon and a title: in a bar the button is an item that shows the icon.
protocol NavigationBarItemLabel {}

/// Whether a button with the label is an item that shows an icon: on iOS 26 an image alone is one too, and so is one of several.
func isNavigationBarIcon(_ label: Any.Type) -> Bool {
    label is any NavigationBarItemLabel.Type || _HeadlessLook.isGlass && label is any GlassBarIcon.Type
}

protocol GlassBarIcon {}

extension Image: GlassBarIcon {}

extension Label: GlassBarIcon {}

extension ProgressView: GlassBarIcon {}

extension ModifiedContent: GlassBarIcon where Content: GlassBarIcon {}

extension _ConditionalContent: GlassBarIcon where TrueContent: GlassBarIcon, FalseContent: GlassBarIcon {}

extension Label: NavigationBarItemLabel {}

extension _ConditionalContent: NavigationBarItemLabel where TrueContent: NavigationBarItemLabel, FalseContent: NavigationBarItemLabel {}

extension ModifiedContent: NavigationBarItemLabel where Content: NavigationBarItemLabel {}

private struct IsNavigationBarItemKey: EnvironmentKey {
    static var defaultValue: Bool { false }
}

extension EnvironmentValues {
    /// Whether the button's label is a `NavigationBarItemLabel`.
    var isNavigationBarItem: Bool {
        get { self[IsNavigationBarItemKey.self] }
        set { self[IsNavigationBarItemKey.self] = newValue }
    }
}

extension View {
    /// Presents a menu of `content` beside this view. A menu's own label (`isAroundLabel`) has room around it, and in
    /// the window's lower half the menu is over it, its rows the other way. `outsets` are how far past the control's sides
    /// the menu may be; one that `mayBeOver` is over it in the lower half too, its rows as they are. `around` is how much of
    /// the control's height a menu that covers it covers too.
    func opensMenu<Content: View>(isPresented: Binding<Bool>, isAroundLabel: Bool = false, mayBeOver: Bool = false, outsets: EdgeInsets = EdgeInsets(), around: CGFloat = 0, @ViewBuilder content: @escaping () -> Content) -> some View {
        modifier(OpensMenu(isPresented: isPresented, isAroundLabel: isAroundLabel, mayBeOver: mayBeOver, outsets: outsets, around: around, menu: content))
    }
}

private struct OpensMenu<Menu: View>: ViewModifier {
    @Binding var isPresented: Bool
    var isAroundLabel: Bool
    var mayBeOver: Bool
    var outsets: EdgeInsets
    var around: CGFloat
    var menu: () -> Menu

    @Environment(\.barItemPlace) private var place
    @Environment(\.layoutDirection) private var direction

    func body(content: Content) -> some View {
        let isInBar = switch place { case .edge?, .glass?: true; default: false }
        // What is behind a menu keeps its tint (motu's Rooms, run 52219247254).
        // (In iOS 26 a menu's own label becomes the menu.)
        content.opacity(_HeadlessLook.isGlass && isAroundLabel && isPresented ? 0 : 1).presenting(.card, isPresented: $isPresented) { context in
            var anchor = context.anchor
            if _HeadlessLook.isGlass {
                // The menu is over the control, from its top, or its bottom in the window's lower half.
            } else if isInBar, anchor.height < Self.barHeight {
                // At a navigation bar's end it hangs from the bar's own button, as tall as the bar and 8 wider at each
                // side than what it shows (Allium's and FileManager's 34-point symbols, motu's runs 52068125286 and
                // 52137570800: a menu from 144 to 394 whose top is at 101, as under Harbour's button from 349.33 to 394).
                anchor = anchor.insetBy(dx: -8, dy: (anchor.height - Self.barHeight) / 2)
            } else if !isInBar, isAroundLabel {
                // motu's Places, run 52224904988: at sixteen places in the window.
                anchor = anchor.insetBy(dx: -16, dy: -12)
            } else {
                let (left, right) = direction == .leftToRight ? (outsets.leading, outsets.trailing) : (outsets.trailing, outsets.leading)
                anchor = CGRect(x: anchor.minX - left, y: anchor.minY - outsets.top, width: anchor.width + left + right, height: anchor.height + outsets.top + outsets.bottom)
            }
            return AnyView(MenuLayer(content: menu(), anchor: anchor, mayBeOver: isAroundLabel && !(_HeadlessLook.isGlass && isInBar) || (mayBeOver && !isInBar), mayTurn: isAroundLabel, around: _HeadlessLook.pick(around, glass: 0), dismiss: context.dismiss))
        }
    }

    private static var barHeight: CGFloat { 44 }
}

// MARK: - OpenMenuKey

private struct MenuMarksAnywayKey: EnvironmentKey {
    static var defaultValue: Bool { false }
}

extension EnvironmentValues {
    /// Whether a menu's row has a mark though it is not chosen.
    var menuMarksAnyway: Bool {
        get { self[MenuMarksAnywayKey.self] }
        set { self[MenuMarksAnywayKey.self] = newValue }
    }
}

private struct OpenMenuKey: EnvironmentKey {
    static var defaultValue: DismissAction? { nil }
}

extension EnvironmentValues {
    /// In an open menu, what closes it.
    var openMenu: DismissAction? {
        get { self[OpenMenuKey.self] }
        set { self[OpenMenuKey.self] = newValue }
    }
}

// MARK: - MenuLayer

private enum MenuMetrics {
    static let width: CGFloat = 250
    /// (iOS 26, TwentySix, ios-apps-26 run 53256070733: rows of 42 with no line between them, 10 over and under them, an
    /// icon 40 in and a title 64 in, a line 24 in, in the middle of 21, between two sections.)
    static var rowHeight: CGFloat { _HeadlessLook.pick(43 + 2.0 / 3, glass: 42) }
    static var cornerRadius: CGFloat { _HeadlessLook.pick(13, glass: 34) }
    static let margin: CGFloat = 16
    static let glassIcon: CGFloat = 40
    static let glassTitle: CGFloat = 64 + 1.0 / 3
    static let glassPlainTitle: CGFloat = 28
    static let glassGap: CGFloat = 21
    static let glassEnds: CGFloat = 10
    static let gap: CGFloat = 8
    /// From the window's edges, and from the control.
    static let clearance: CGFloat = 8
    static let controlGap: CGFloat = 1.0 / 3
    /// Between a view held and its context menu.
    static let contextGap: CGFloat = 16
    /// From a view lifted to the window's safe area under it (Presses' last card goes up by 4).
    static let liftClearance: CGFloat = 20
    /// Between a card and the control that opened it, and from its end to the control's where it is not around its middle.
    static let cardGap: CGFloat = 9
    static let cardOutset: CGFloat = 3 + 1.0 / 3
    /// What a menu with a menu in it has before its rows' titles, for that one's arrow.
    static let arrowRoom: CGFloat = 16
    /// The width an icon is in the middle of, at the row's margin.
    static let iconWidth: CGFloat = 24
}

/// The card a menu is on. Its shadow is that of its shape alone, not drawn again for each thing on it.
private struct MenuCard: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: MenuMetrics.cornerRadius, style: .continuous)
        if _HeadlessLook.isGlass {
            content
                .clipShape(shape)
                .background { GlassPane(kind: .menu, shape: shape) }
        } else {
        content
            .clipShape(shape)
            .background { shape.fill(scheme == .dark ? Color(red: 31 / 255, green: 33 / 255, blue: 35 / 255) : Color(white: 0.97)).shadow(color: .black.opacity(0.2), radius: 32) }
        }
    }
}

/// What parts a menu's sections, and its rows' line.
private struct MenuGapColor: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View { scheme == .dark ? _HeadlessLook.pick(Color.black.opacity(0.18), glass: Color.white.opacity(0.1)) : Color.black.opacity(0.08) }
}

extension View {
    /// Presents a card of `content`, as large as it is, beside this view: what a compact date picker opens.
    func opensCard<Content: View>(isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> Content) -> some View {
        presenting(.card, isPresented: isPresented) { context in
            AnyView(CardLayer(content: content(), anchor: context.anchor, dismiss: context.dismiss))
        }
    }
}

private struct CardLayer<Content: View>: View {
    var content: Content
    var anchor: CGRect
    var dismiss: DismissAction

    var body: some View {
        GeometryReader { proxy in
            CardPlacement(anchor: anchor, origin: proxy.frame(in: .global).origin) {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { dismiss() }
                    .accessibilityHidden(true)
                content
                    // Not that of the value it is opened from.
                    .foregroundStyle(Color.primary)
                    .modifier(MenuCard())
                    .accessibilityElement(children: .contain)
                    .accessibilityAddTraits(.isModal)
            }
        }
    }
}

/// A view held, sharp in the blurred window, and its menu under it, or over it where there is no room.
struct ContextMenuLayer: View {
    var content: ContextMenuContent
    var anchor: CGRect
    var cornerRadius: CGFloat
    /// How the view held is lifted, for the view to go there; nil: it stays as it is.
    var lift: Binding<ContextMenuLift>?
    var dismiss: DismissAction

    var body: some View {
        GeometryReader { proxy in
            let origin = proxy.frame(in: .global).origin
            let there = anchor.offsetBy(dx: -origin.x, dy: -origin.y)
            let lifted = lift == nil || content.preview != nil ? there : ContextMenuLift.rect(of: there, in: proxy.size)
            let backdrop = ContextMenuBackdrop(hole: content.preview == nil ? lifted : .null, cornerRadius: cornerRadius)
            ZStack(alignment: .topLeading) {
                // (iOS 26 dims what is around, and blurs none of it: TwentySix, ios-apps-26 run 53280030438.)
                backdrop.fill(_HeadlessLook.pick(AnyShapeStyle(.ultraThinMaterial), glass: AnyShapeStyle(Color.black.opacity(0.19))), style: FillStyle(eoFill: true))
                    .overlay { if !_HeadlessLook.isGlass { backdrop.fill(Color.black.opacity(0.16), style: FillStyle(eoFill: true)) } }
                    .accessibilityHidden(true)
                    .onAppear { lift?.wrappedValue = ContextMenuLift(from: there, to: lifted) }
                ContextMenuPlacement(anchor: lifted) {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture { dismiss() }
                        .accessibilityHidden(true)
                    ScrollView(.vertical) { MenuRows(content: content.menu) }
                        .modifier(MenuCard())
                        .environment(\.openMenu, dismiss)
                        .environment(\.afterButtonAction, dismiss)
                        .accessibilityElement(children: .contain)
                        .accessibilityAddTraits(.isModal)
                    if let preview = content.preview {
                        preview
                            .background(.background)
                            .clipShape(RoundedRectangle(cornerRadius: MenuMetrics.cornerRadius, style: .continuous))
                    }
                }
            }
        }
    }
}

/// A view held grows by 15 %, no wider than the window but its margins, around its middle, inside those margins (motu's
/// Presses, run 52182320451: 120 by 90 at 16 is 138⅓ by 103⅔ there; 370 by 90 stays so).
struct ContextMenuLift: Equatable {
    var scale: CGFloat = 1
    var offset: CGSize = .zero

    init() {}

    init(from: CGRect, to: CGRect) {
        guard from.width > 0 else { return }
        scale = to.width / from.width
        offset = CGSize(width: to.midX - from.midX, height: to.midY - from.midY)
    }

    static func rect(of view: CGRect, in window: CGSize) -> CGRect {
        guard view.width > 0, view.height > 0 else { return view }
        let margin = MenuMetrics.margin
        let scale = max(1, min(1.15, (window.width - 2 * margin) / view.width))
        let size = CGSize(width: view.width * scale, height: view.height * scale)
        let x = min(max(view.midX - size.width / 2, margin), max(margin, window.width - margin - size.width))
        let y = min(view.midY - size.height / 2, max(margin, window.height - MenuMetrics.liftClearance - size.height))
        return CGRect(x: x, y: y, width: size.width, height: size.height)
    }
}

/// The whole window but the view held.
private struct ContextMenuBackdrop: Shape {
    var hole: CGRect
    var cornerRadius: CGFloat

    nonisolated func path(in rect: CGRect) -> Path {
        // Past the safe area, to the window's edges.
        var path = Path(rect.insetBy(dx: -200, dy: -200))
        if !hole.isNull { path.addRoundedRect(in: hole, cornerSize: CGSize(width: cornerRadius, height: cornerRadius), style: .continuous) }
        return path
    }
}

private struct ContextMenuPlacement: Layout {
    var anchor: CGRect

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count >= 2 else { return }
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
        let gap = MenuMetrics.contextGap, clearance = MenuMetrics.clearance
        let width = min(MenuMetrics.width, bounds.width - 2 * clearance)
        let wanted = subviews[1].sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        var held = anchor.offsetBy(dx: bounds.minX, dy: bounds.minY)
        if subviews.count > 2 {
            // A preview is around the middle of what was held, all of it in the window with the menu.
            let size = subviews[2].sizeThatFits(ProposedViewSize(width: bounds.width - 2 * MenuMetrics.margin, height: max(0, bounds.height - wanted - gap - 2 * clearance)))
            held = CGRect(x: held.midX - size.width / 2, y: held.midY - size.height / 2, width: size.width, height: size.height)
            held.origin.x = min(max(held.minX, bounds.minX + MenuMetrics.margin), max(bounds.maxX - MenuMetrics.margin - size.width, bounds.minX + MenuMetrics.margin))
            held.origin.y = min(max(held.minY, bounds.minY + clearance), max(bounds.maxY - clearance - wanted - gap - size.height, bounds.minY + clearance))
            subviews[2].place(at: held.origin, proposal: ProposedViewSize(size))
        }
        let under = bounds.maxY - clearance - held.maxY - gap, over = held.minY - gap - bounds.minY - clearance
        let isUnder = wanted <= under || under >= over
        let height = min(wanted, max(isUnder ? under : over, MenuMetrics.rowHeight))
        // Around its middle, inside the window's margins.
        let margin = MenuMetrics.margin
        subviews[1].place(
            at: CGPoint(
                x: min(max(held.midX - width / 2, bounds.minX + margin), max(bounds.maxX - margin - width, bounds.minX + margin)),
                y: isUnder ? held.maxY + gap : held.minY - gap - height
            ),
            proposal: ProposedViewSize(width: width, height: height)
        )
    }
}

private struct MenuLayer<Content: View>: View {
    var content: Content
    var anchor: CGRect
    /// Whether it is over a control in the window's lower half, and its rows then the other way.
    var mayBeOver = false
    var mayTurn = false
    var around: CGFloat = 0
    var dismiss: DismissAction

    var body: some View {
        GeometryReader { proxy in
            let origin = proxy.frame(in: .global).origin
            let isOver = mayBeOver && anchor.midY - origin.y > proxy.size.height / 2
            MenuPlacement(anchor: anchor, isOver: isOver, around: around, safeArea: proxy.safeAreaInsets, origin: origin) {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { dismiss() }
                    .accessibilityHidden(true)
                ScrollView(.vertical) {
                    MenuRows(content: content, isTurned: isOver && mayTurn)
                }
                .modifier(MenuCard())
                .environment(\.openMenu, dismiss)
                .environment(\.afterButtonAction, dismiss)
                .accessibilityElement(children: .contain)
                .accessibilityAddTraits(.isModal)
            }
        }
    }
}

/// A menu under its control, or over it where there is no room under it, inside the window; as tall as its
/// rows, or as the room there is (it scrolls).
private struct MenuPlacement: Layout {
    var anchor: CGRect
    var isOver: Bool
    var around: CGFloat
    var safeArea: EdgeInsets
    var origin: CGPoint

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
        let clearance = MenuMetrics.clearance
        let anchor = anchor.offsetBy(dx: bounds.minX - origin.x, dy: bounds.minY - origin.y)
        let width = min(MenuMetrics.width, bounds.width - 2 * clearance)
        let wanted = subviews[1].sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        if _HeadlessLook.isGlass { return placeGlass(subviews[1], in: bounds, at: anchor, width: width, wanted: wanted) }
        let under = bounds.maxY - clearance - (anchor.maxY + MenuMetrics.controlGap)
        let over = anchor.minY - MenuMetrics.controlGap - (bounds.minY + clearance)
        // Where it fits neither under nor over, it is over the control too, as long as the window but for the control's
        // height (motu's PathMapper, run 52525879179: 25 rows from the safe area's top, 749⅓ of 778, a control of 28⅔). Over one in
        // the window's upper half it is at the safe area's bottom (motu's Twelfths, ios-apps run 53094336233: from 82 to 840,
        // over words 20⅓ high at 69 and at 108.67).
        let covers = wanted > under && wanted > over
        let isUnder = !covers && !isOver && (wanted <= under || under >= over)
        let height = min(wanted, max(covers ? bounds.height - (anchor.height - around) : isUnder ? under : over, MenuMetrics.rowHeight))
        // Around a control in the window's middle; from the near edge of any other.
        let side = anchor.midX - bounds.midX
        let x = abs(side) < 1 ? anchor.midX - width / 2 : side < 0 ? anchor.minX : anchor.maxX - width
        subviews[1].place(
            at: CGPoint(
                x: min(max(x, bounds.minX + clearance), max(bounds.maxX - clearance - width, bounds.minX + clearance)),
                y: isUnder ? anchor.maxY + MenuMetrics.controlGap : !covers ? anchor.minY - MenuMetrics.controlGap - height : isOver ? bounds.minY : bounds.maxY - height
            ),
            proposal: ProposedViewSize(width: width, height: height)
        )
    }
}

extension MenuPlacement {
    private func placeGlass(_ card: LayoutSubview, in bounds: CGRect, at anchor: CGRect, width: CGFloat, wanted: CGFloat) {
        let clearance = MenuMetrics.clearance
        let height = min(wanted, bounds.height - 2 * clearance)
        let side = anchor.midX - bounds.midX
        let x = abs(side) < 1 ? anchor.midX - width / 2 : side < 0 ? anchor.minX : anchor.maxX - width
        let y = isOver ? anchor.maxY - height : anchor.minY
        card.place(
            at: CGPoint(
                x: min(max(x, bounds.minX + clearance), max(bounds.maxX - clearance - width, bounds.minX + clearance)),
                y: min(max(y, bounds.minY + clearance), max(bounds.maxY - clearance - height, bounds.minY + clearance))
            ),
            proposal: ProposedViewSize(width: width, height: height)
        )
    }
}

/// A card as large as its content, around the middle of its control or ending with it, under it where there is room
/// (motu's Presses, run 52182320451: a calendar's, 320 wide).
private struct CardPlacement: Layout {
    var anchor: CGRect
    var origin: CGPoint

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
        let clearance = MenuMetrics.clearance, gap = MenuMetrics.cardGap
        let anchor = anchor.offsetBy(dx: bounds.minX - origin.x, dy: bounds.minY - origin.y)
        let size = subviews[1].sizeThatFits(ProposedViewSize(width: nil, height: nil))
        var x = anchor.midX - size.width / 2
        if x + size.width > bounds.maxX - MenuMetrics.margin { x = anchor.maxX + MenuMetrics.cardOutset - size.width }
        if x < bounds.minX + MenuMetrics.margin { x = anchor.minX - MenuMetrics.cardOutset }
        x = min(max(x, bounds.minX + clearance), max(bounds.maxX - clearance - size.width, bounds.minX + clearance))
        var y = anchor.maxY + gap
        if y + size.height > bounds.maxY - clearance {
            // Over it, or where it fits.
            y = anchor.minY - gap - size.height >= bounds.minY + clearance ? anchor.minY - gap - size.height : max(bounds.minY + clearance, bounds.maxY - clearance - size.height)
        }
        subviews[1].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
    }
}

// MARK: - MenuRows

/// A menu's rows: a hairline between two, a gap between two sections, a section's header over its rows.
private struct MenuRows<Content: View>: View {
    var content: Content
    /// Whether its first row is the lowest.
    var isTurned = false

    /// Whether there is a menu in it: its rows' titles leave its arrow room.
    @State private var hasArrow = false
    /// Whether one of its rows has an icon or a mark, which iOS 26 has before the titles.
    @State private var hasIcon = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Group(sections: content
                .buttonStyle(MenuRowStyle())
                .pickerStyle(SectionPickerStyle())
                .toggleStyle(MenuToggleStyle())
                .labelStyle(MenuLabelStyle())
                .dividerStyle(MenuDividerStyle())
            ) { sections in
                ForEach(Array(turned(sections).enumerated()), id: \.element.id) { index, section in
                    if index > 0 {
                        if _HeadlessLook.isGlass { GlassMenuLine() } else { MenuGapColor().frame(height: MenuMetrics.gap) }
                    }
                    ForEach(section.header) { header in
                        header
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, _HeadlessLook.pick(MenuMetrics.margin, glass: MenuMetrics.glassPlainTitle))
                            .padding(EdgeInsets(top: 10, leading: 0, bottom: 8, trailing: 0))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    ForEach(Array(turned(section.content).enumerated()), id: \.element.id) { pair in
                        if !_HeadlessLook.isGlass, pair.offset > 0 || !section.header.isEmpty {
                            MenuHairline()
                        }
                        pair.element
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
        .font(.body)
        .padding(.vertical, _HeadlessLook.pick(0, glass: MenuMetrics.glassEnds))
        .frame(maxWidth: .infinity)
        .environment(\.menuHasIcon, hasIcon)
        .onPreferenceChange(MenuIconKey.self) { hasIcon = $0 }
        .transformPreference(MenuIconKey.self) { $0 = false }
        .environment(\.menuArrowRoom, hasArrow ? MenuMetrics.arrowRoom : 0)
        .onPreferenceChange(MenuArrowKey.self) { hasArrow = $0 }
        .transformPreference(MenuArrowKey.self) { $0 = false }
    }

    private func turned<C: Collection>(_ all: C) -> [C.Element] { isTurned ? all.reversed() : Array(all) }
}

private struct MenuArrowKey: PreferenceKey {
    static var defaultValue: Bool { false }
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

private struct MenuIconKey: PreferenceKey {
    static var defaultValue: Bool { false }
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

private struct MenuHasIconKey: EnvironmentKey {
    static var defaultValue: Bool { false }
}

extension EnvironmentValues {
    fileprivate var menuHasIcon: Bool {
        get { self[MenuHasIconKey.self] }
        set { self[MenuHasIconKey.self] = newValue }
    }
}

private struct GlassMenuLine: View {
    var body: some View {
        MenuGapColor()
            .frame(height: 1)
            .padding(.horizontal, 24)
            .frame(height: MenuMetrics.glassGap)
    }
}

private struct MenuArrowRoomKey: EnvironmentKey {
    static var defaultValue: CGFloat { 0 }
}

extension EnvironmentValues {
    fileprivate var menuArrowRoom: CGFloat {
        get { self[MenuArrowRoomKey.self] }
        set { self[MenuArrowRoomKey.self] = newValue }
    }
}

/// A divider among a menu's rows sets them apart as two sections (Harbour's menu): the gap, with the hairlines
/// before and after it.
private struct MenuDividerStyle: DividerStyle {
    func makeBody(configuration: Configuration) -> some View { Gap() }

    private struct Gap: View {
        @Environment(\.pixelLength)
        private var pixelLength

        var body: some View {
            if _HeadlessLook.isGlass { GlassMenuLine() } else { MenuGapColor().frame(height: MenuMetrics.gap - 2 * pixelLength) }
        }
    }
}

private struct MenuHairline: View {
    @Environment(\.pixelLength)
    private var pixelLength

    var body: some View {
        ListMetrics.separator.frame(height: pixelLength)
    }
}

/// A row: what it says from its leading margin, and what marks it at its trailing one.
private struct MenuRow<Label: View, Mark: View>: View {
    var label: Label
    var mark: Mark?
    /// A menu's in the menu: before its title.
    var arrow: Image?

    @Environment(\.isEnabled)
    private var isEnabled

    @Environment(\.menuArrowRoom)
    private var arrowRoom

    @Environment(\.menuHasIcon)
    private var hasIcon

    var body: some View {
        if _HeadlessLook.isGlass { glass } else { row }
    }

    /// Its icon or its mark is before the title; a menu's arrow is at the end.
    private var glass: some View {
        HStack(spacing: MenuMetrics.gap) {
            label.frame(maxWidth: .infinity, alignment: .leading)
            if let arrow { arrow.font(.system(size: 13, weight: .semibold)).accessibilityHidden(true) }
        }
        .padding(.leading, hasIcon ? MenuMetrics.glassTitle : MenuMetrics.glassPlainTitle)
        .padding(.trailing, MenuMetrics.margin)
        .overlay(alignment: .leading) {
            if let mark {
                mark.font(.system(size: 15, weight: .semibold)).frame(width: 2 * (MenuMetrics.glassIcon - 20)).offset(x: 20).accessibilityHidden(true)
                    .preference(key: MenuIconKey.self, value: true)
            }
        }
        .padding(.vertical, 10)
        .frame(minHeight: MenuMetrics.rowHeight)
        .opacity(isEnabled ? 1 : 0.3)
        .contentShape(Rectangle())
    }

    private var row: some View {
        HStack(spacing: MenuMetrics.gap) {
            label
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, arrowRoom)
        .overlay(alignment: .leading) {
            // Before the titles, which all leave it room (motu's PathMapper, run 52525879179: from 11 to 26⅓ of the menu).
            if let mark {
                mark.font(.system(size: 15, weight: .semibold)).frame(width: 15 + 1.0 / 3).offset(x: -5).accessibilityHidden(true)
                    .preference(key: MenuArrowKey.self, value: true)
            }
            // Ending 8 before the title (motu's Presses, run 52182320451: from 13⅔ to 24 of the menu, the title at 32).
            if let arrow {
                arrow.font(.system(size: 13, weight: .semibold)).frame(width: 12).offset(x: -3).accessibilityHidden(true)
            }
        }
        .padding(.horizontal, MenuMetrics.margin)
        .padding(.vertical, 11)
        .frame(minHeight: MenuMetrics.rowHeight)
        .opacity(isEnabled ? 1 : 0.3)
        .contentShape(Rectangle())
    }
}

/// A button in a menu: its row, which acts and closes the menu, unless told to keep it open
/// (`menuActionDismissBehavior(.disabled)`).
private struct MenuRowStyle: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        MenuRowButton(role: configuration.role, trigger: configuration.trigger) {
            MenuRow(label: configuration.label, mark: EmptyView?.none)
        }
    }
}

private struct MenuRowButton<Label: View>: View {
    var role: ButtonRole?
    var trigger: () -> Void
    @ViewBuilder var label: Label

    @Environment(\.openMenu)
    private var openMenu

    @Environment(\.menuActionDismissBehavior)
    private var behavior

    var body: some View {
        Button {
            trigger()
            if behavior != .disabled { openMenu?() }
        } label: {
            label.foregroundStyle(role == .destructive ? Color.red : Color.primary)
        }
        .buttonStyle(.plain)
    }
}

/// A toggle in a menu, and a picker's option: its row, marked while it is on.
struct MenuToggleStyle: ToggleStyle {
    @Environment(\.menuMarksAnyway) private var marksAnyway

    func makeBody(configuration: Configuration) -> some View {
        MenuRowButton(role: nil, trigger: { configuration.isOn.toggle() }) {
            MenuRow(
                label: configuration.label,
                mark: configuration.isOn || marksAnyway ? Image(systemName: "checkmark") : nil
            )
        }
        .accessibilityAddTraits(configuration.isOn ? .isSelected : [])
    }
}

/// A label in a menu: its title, then its icon at the row's end.
private struct MenuLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        if _HeadlessLook.isGlass {
            configuration.title
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .leading) {
                    configuration.icon
                        .font(.system(size: 15))
                        .imageScale(.large)
                        .frame(width: 40)
                        .offset(x: MenuMetrics.glassIcon - MenuMetrics.glassTitle - 20)
                        .preference(key: MenuIconKey.self, value: true)
                }
        } else {
        HStack(spacing: MenuMetrics.gap) {
            configuration.title
                .frame(maxWidth: .infinity, alignment: .leading)
            configuration.icon
                .frame(width: MenuMetrics.iconWidth)
        }
        }
    }
}

/// A menu in a menu: its row, and under it, once opened, its own rows.
private struct Submenu<Label: View, Content: View>: View {
    var label: Label
    var content: Content

    @State
    private var isOpen = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                isOpen.toggle()
            } label: {
                MenuRow(
                    label: label,
                    mark: EmptyView?.none,
                    arrow: Image(systemName: isOpen ? "chevron.down" : "chevron.forward")
                )
            }
            .buttonStyle(.plain)
            .environment(\.afterButtonAction, nil)
            .preference(key: MenuArrowKey.self, value: true)
            if isOpen {
                MenuHairline()
                MenuRows(content: content)
            }
        }
    }
}
#endif
