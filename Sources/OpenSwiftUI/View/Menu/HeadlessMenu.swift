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
import OpenSwiftUICore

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
                .opensMenu(isPresented: $isPresented) { content }
                .modifier(NavigationBarMenuButton(isText: Label.self == Text.self))
        }
    }
}

/// In a navigation bar, the menu's button is a bar item (`NavigationBarItemRoom`), unless it says its title in words
/// (GoCycling's "Date ↓"), which is as any button.
private struct NavigationBarMenuButton: ViewModifier {
    var isText: Bool

    @Environment(\.navigationBarItemEdge)
    private var edge

    func body(content: Content) -> some View {
        if let edge, !isText {
            // The margin is taken outside the button, whose whole frame the menu hangs from.
            content.buttonStyle(BarStyle(edge: edge)).modifier(NavigationBarItemMargin(edge: edge))
        } else {
            content
        }
    }

    private struct BarStyle: ButtonStyle {
        var edge: HorizontalEdge

        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .foregroundStyle(.tint)
                .opacity(configuration.isPressed ? 0.2 : 1)
                .modifier(NavigationBarItemRoom(edge: edge))
        }
    }
}

/// The room of a bar item that shows an icon: 44 tall, 8 on the outer side, in the bar's margin, and 11 on the inner
/// (Harbour's "more" and "create stack", cronica's "filters" and "display style": each 19 wider than its symbol).
struct NavigationBarItemRoom: ViewModifier {
    var edge: HorizontalEdge

    static let outer: CGFloat = 8
    static let inner: CGFloat = 11

    func body(content: Content) -> some View {
        content
            .padding(.leading, edge == .leading ? Self.outer : Self.inner)
            .padding(.trailing, edge == .leading ? Self.inner : Self.outer)
            .frame(height: NavigationBar.barHeight)
            .contentShape(Rectangle())
    }
}

/// The outer room of such an item, in the bar's margin.
struct NavigationBarItemMargin: ViewModifier {
    var edge: HorizontalEdge?

    func body(content: Content) -> some View {
        content.padding(edge == .leading ? .leading : .trailing, edge == nil ? 0 : -NavigationBarItemRoom.outer)
    }
}

/// The same of a button that is an item by its label.
struct NavigationBarButtonMargin: ViewModifier {
    @Environment(\.navigationBarItemEdge)
    private var edge

    @Environment(\.isNavigationBarItem)
    private var isItem

    func body(content: Content) -> some View {
        content.modifier(NavigationBarItemMargin(edge: isItem ? edge : nil))
    }
}

/// A button's label with an icon and a title: in a bar the button is an item that shows the icon.
protocol NavigationBarItemLabel {}

extension Label: NavigationBarItemLabel {}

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
    /// Presents a menu of `content` beside this view.
    func opensMenu<Content: View>(isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> Content) -> some View {
        presenting(.popover, isPresented: isPresented) { context in
            AnyView(MenuLayer(content: content(), anchor: context.anchor, dismiss: context.dismiss))
        }
    }
}

// MARK: - OpenMenuKey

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
    static let rowHeight: CGFloat = 43 + 2.0 / 3
    static let cornerRadius: CGFloat = 13
    static let margin: CGFloat = 16
    static let gap: CGFloat = 8
    /// From the window's edges, and from the control.
    static let clearance: CGFloat = 8
    static let controlGap: CGFloat = 1.0 / 3
    /// The width an icon is in the middle of, at the row's margin.
    static let iconWidth: CGFloat = 24
}

private struct MenuLayer<Content: View>: View {
    var content: Content
    var anchor: CGRect
    var dismiss: DismissAction

    var body: some View {
        GeometryReader { proxy in
            MenuPlacement(anchor: anchor, safeArea: proxy.safeAreaInsets, origin: proxy.frame(in: .global).origin) {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { dismiss() }
                    .accessibilityHidden(true)
                ScrollView(.vertical) {
                    MenuRows(content: content)
                }
                .background { Color(white: 0.97) }
                .clipShape(RoundedRectangle(cornerRadius: MenuMetrics.cornerRadius, style: .continuous))
                .shadow(color: .black.opacity(0.2), radius: 32)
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
        let under = bounds.maxY - clearance - (anchor.maxY + MenuMetrics.controlGap)
        let over = anchor.minY - MenuMetrics.controlGap - (bounds.minY + clearance)
        let isUnder = wanted <= under || under >= over
        let height = min(wanted, max(isUnder ? under : over, MenuMetrics.rowHeight))
        let isLeading = anchor.midX <= bounds.midX
        let x = isLeading ? anchor.minX : anchor.maxX - width
        subviews[1].place(
            at: CGPoint(
                x: min(max(x, bounds.minX + clearance), max(bounds.maxX - clearance - width, bounds.minX + clearance)),
                y: isUnder ? anchor.maxY + MenuMetrics.controlGap : anchor.minY - MenuMetrics.controlGap - height
            ),
            proposal: ProposedViewSize(width: width, height: height)
        )
    }
}

// MARK: - MenuRows

/// A menu's rows: a hairline between two, a gap between two sections, a section's header over its rows.
private struct MenuRows<Content: View>: View {
    var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Group(sections: content
                .buttonStyle(MenuRowStyle())
                .pickerStyle(SectionPickerStyle())
                .toggleStyle(MenuToggleStyle())
                .labelStyle(MenuLabelStyle())
                .dividerStyle(MenuDividerStyle())
            ) { sections in
                ForEach(Array(sections.enumerated()), id: \.element.id) { index, section in
                    if index > 0 {
                        Color.black.opacity(0.08).frame(height: MenuMetrics.gap)
                    }
                    ForEach(section.header) { header in
                        header
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, MenuMetrics.margin)
                            .padding(.vertical, 6)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    ForEach(section.content.enumerated(), id: \.element.id) { pair in
                        if pair.offset > 0 || !section.header.isEmpty {
                            MenuHairline()
                        }
                        pair.element
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
        .font(.body)
        .frame(maxWidth: .infinity)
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
            Color.black.opacity(0.08).frame(height: MenuMetrics.gap - 2 * pixelLength)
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

    @Environment(\.isEnabled)
    private var isEnabled

    var body: some View {
        HStack(spacing: MenuMetrics.gap) {
            label
                .frame(maxWidth: .infinity, alignment: .leading)
            if let mark {
                mark
                    .accessibilityHidden(true)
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
    func makeBody(configuration: Configuration) -> some View {
        MenuRowButton(role: nil, trigger: { configuration.isOn.toggle() }) {
            MenuRow(
                label: configuration.label,
                mark: configuration.isOn ? Image(systemName: "checkmark") : nil
            )
        }
        .accessibilityAddTraits(configuration.isOn ? .isSelected : [])
    }
}

/// A label in a menu: its title, then its icon at the row's end.
private struct MenuLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: MenuMetrics.gap) {
            configuration.title
                .frame(maxWidth: .infinity, alignment: .leading)
            configuration.icon
                .frame(width: MenuMetrics.iconWidth)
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
                    mark: Image(systemName: isOpen ? "chevron.down" : "chevron.forward").imageScale(.small)
                )
            }
            .buttonStyle(.plain)
            .environment(\.afterButtonAction, nil)
            if isOpen {
                MenuHairline()
                MenuRows(content: content)
            }
        }
    }
}
#endif
