//
//  PresentationLayers.swift
//  OpenSwiftUI
//
//  Status: WIP. What a sheet and an alert draw once presented, and how they reach the window: each
//  presenting modifier hands its layer to the headless renderer's root (OpenSwiftUICore's
//  HeadlessPresentationRoot), which draws it over the app and moves it as the oracle's presentations
//  move. Where no root presents (a view rendered to fit, as the oracle's snapshots of a view are), what
//  is presented is not drawn.

import Foundation
@_spi(ForOpenSwiftUIOnly)
@_spi(Headless)
@_spi(Headless) import OpenSwiftUICore

/// What a presented layer is drawn with.
struct PresentationContext {
    /// How it dismisses itself.
    var dismiss: DismissAction
    /// Where the view that presents it is in the window: what a popover points at.
    var anchor: CGRect
    /// Whether the window is regular in width, as an iPad's: a sheet is a form sheet there, a
    /// confirmation dialog a popover.
    var isRegular: Bool
    /// Whether what can be a popover is one: in a regular width, or its content asks not to be adapted.
    var isPopover = false
    /// Told what the content asks of a compact width.
    var adapt: (PresentationAdaptation.Storage) -> Void = { _ in }
}

extension View {
    /// What a presentation tells its content: that it is presented, and how to dismiss itself, through
    /// `dismiss` and the older `presentationMode` alike.
    func presented(_ dismiss: DismissAction) -> some View {
        // One view: several side by side are a column, as at a window's root (motu's Rooms, run 52217632897).
        _UnaryViewAdaptor(self).transformEnvironment(\.self) { environment in
            environment.dismiss = dismiss
            environment.isPresented = true
            environment.navigationSpan = nil
            environment.tabBarTop = nil
            environment.presentationMode = Binding(
                get: { PresentationMode(isPresented: true) },
                set: { mode in if !mode.isPresented { MainActor.assumeIsolated { dismiss() } } }
            )
        }
    }
}

/// Presents a layer over the window while `isPresented` is true.
struct PresentationModifier: ViewModifier {
    var kind: PresentedLayer.Kind
    /// What it is in a regular width, when that differs.
    var regularKind: PresentedLayer.Kind?
    var isPresented: Binding<Bool>
    var onDismiss: (() -> Void)?
    var place = PopoverPlace()
    /// The layer, given how it is drawn; nil when there is nothing to present.
    var layer: (PresentationContext) -> AnyView?

    @State
    private var id = PresentationCounters.nextID()

    /// Where the presenting view is in the window.
    @State
    private var anchor: CGRect = .zero

    @Environment(\.horizontalSizeClass)
    private var sizeClass

    /// What the content asks of a compact width: known once it is made, and kept for the next time.
    @State
    private var adaptation = PresentationAdaptation.Storage.automatic

    /// Dismissed, though the binding still says true (its setter does something else): it stays away until the
    /// binding has said false (the oracle, motu's recording of pwnagotchi, run 51589440962: an alert's OK).
    @State
    private var isDismissed = false

    func body(content: Content) -> some View {
        let binding = isPresented
        let dismiss = DismissAction {
            binding.wrappedValue = false
            if binding.wrappedValue { isDismissed = true }
        }
        let isRegular = sizeClass == .regular
        let isPopover = regularKind == .popover && (kind == .popover || isRegular || adaptation == .popover || adaptation == .none)
        let anchor = regularKind == .popover ? place.rect(in: anchor) : anchor
        let context = PresentationContext(
            dismiss: dismiss, anchor: anchor, isRegular: isRegular, isPopover: isPopover, adapt: { adaptation = $0 }
        )
        let shown = isRegular || isPopover ? regularKind ?? kind : kind
        content
            .background {
                // Only what a popover points at is followed: a sheet's or an alert's presenter
                // moving (scrolled) updates nothing.
                if [.popover, .card, .contextMenu].contains(kind) || regularKind == .popover {
                    GeometryReader { proxy in
                        Color.clear.onChange(of: proxy.frame(in: .global), initial: true) { _, frame in self.anchor = frame }
                    }
                }
            }
            .background {
                if binding.wrappedValue, !isDismissed, let view = layer(context) {
                    PresentedLayerSource(
                        id: id, kind: shown, view: view,
                        // A popover grows from its arrow's tip, at the bottom of what is said here.
                        anchor: isPopover && place.isAbove ? CGRect(x: anchor.minX, y: anchor.minY, width: anchor.width, height: 0) : anchor,
                        dimming: shown == .actionSheet ? AnyView(ActionSheetDimming(dismiss: dismiss)) : nil
                    )
                }
            }
            .onChange(of: isPresented.wrappedValue) { _, isPresented in
                if !isPresented { isDismissed = false }
            }
            .onChange(of: isPresented.wrappedValue && !isDismissed) { wasPresented, isPresented in
                if wasPresented, !isPresented { onDismiss?() }
            }
    }
}

/// Hands a layer to the root, in the environment of the view that presents it: what is presented inherits
/// it, its environment objects among it, as documented for a sheet.
struct PresentedLayerSource: View {
    var id: Int
    var kind: PresentedLayer.Kind
    var view: AnyView
    var anchor: CGRect
    var dimming: AnyView?

    @Environment(\.self)
    private var environment

    var body: some View {
        let inherited = inherited
        Color.clear.preference(key: PresentedLayersKey.self, value: [
            PresentedLayer(
                id: id, kind: kind, version: PresentationCounters.nextVersion(),
                view: AnyView(view.transformEnvironment(\.self) {
                    // The keyboard is over what is on top, which the root says.
                    let keyboard = $0.headlessKeyboard, scheme = $0.headlessWindowScheme
                    $0 = inherited
                    $0.headlessKeyboard = keyboard
                    if let scheme, scheme != inherited.headlessWindowScheme, inherited.colorScheme == inherited.headlessWindowScheme {
                        $0.colorScheme = scheme
                        $0.headlessWindowScheme = scheme
                    }
                }), anchor: anchor,
                dimming: dimming
            ),
        ])
    }

    /// Without what is said only of where the presenter is: in a row, in a menu, in a stack.
    private var inherited: EnvironmentValues {
        var environment = environment
        environment.isInListRow = false
        environment.openMenu = nil
        environment.navigationPush = nil
        environment.editMode = nil
        environment.afterButtonAction = nil
        environment.barItemPlace = nil
        environment.sheetPull = nil
        environment.imageScale = .medium
        environment.isInPageSheet = false
        environment.isInNavigationLevel = false
        environment.isInCoveredLevel = false
        environment.isNavigationSplitDetail = false
        environment.navigationSplitNext = nil
        environment.listChoosesValue = nil
        environment.navigationSearchAround = nil
        environment.isTintDimmed = false
        // `tint` goes on in what is presented, `accentColor` does not (motu's Tints, ios-apps run 53032234026).
        if [.sheet, .formSheet, .cover, .popover].contains(kind) { environment.accentColor = nil }
        return environment
    }
}

enum PresentationCounters {
    nonisolated(unsafe) private static var lastID = 0
    nonisolated(unsafe) private static var lastVersion = 0

    static func nextID() -> Int {
        lastID += 1
        return lastID
    }

    static func nextVersion() -> Int {
        lastVersion += 1
        return lastVersion
    }
}

extension View {
    func presenting(
        _ kind: PresentedLayer.Kind,
        isPresented: Binding<Bool>,
        onDismiss: (() -> Void)? = nil,
        layer: @escaping (DismissAction) -> AnyView?
    ) -> some View {
        modifier(PresentationModifier(kind: kind, isPresented: isPresented, onDismiss: onDismiss) { layer($0.dismiss) })
    }

    /// Presents a layer drawn from where the presenting view is and how wide the window is, as
    /// `regularKind` in a regular width.
    func presenting(
        _ kind: PresentedLayer.Kind,
        regularKind: PresentedLayer.Kind? = nil,
        isPresented: Binding<Bool>,
        onDismiss: (() -> Void)? = nil,
        place: PopoverPlace = PopoverPlace(),
        context layer: @escaping (PresentationContext) -> AnyView?
    ) -> some View {
        modifier(PresentationModifier(
            kind: kind, regularKind: regularKind, isPresented: isPresented, onDismiss: onDismiss, place: place, layer: layer
        ))
    }
}

/// A binding to whether an optional item is presented: setting it false clears the item.
func presentedBinding<Item>(_ item: Binding<Item?>) -> Binding<Bool> {
    Binding(
        get: { item.wrappedValue != nil },
        set: { if !$0 { item.wrappedValue = nil } }
    )
}

// MARK: - Sheet

/// A page sheet as an iPhone presents it: from 10 points under the window's top safe area to the
/// window's bottom, its full width (SheetMotionProbe, capture 50736231446: the sheet's view rests at
/// 0, 72, 402 × 802 in a 402 × 874 window with a 62-point top safe area), its top corners rounded, on
/// the system background. Its content keeps the window's bottom safe area and has no top one.
struct SheetLayer<Content: View>: View {
    var content: Content
    var dismiss: DismissAction
    /// In a regular width (an iPad): a form sheet, a card in the middle of the window, all its corners
    /// rounded (PresentedLayer.formSheetSize).
    var isForm = false

    /// The sheet's corner radius: a page sheet's two top corners, continuous, which clip its content (its
    /// container on the iPhone: corner=10, masked to the top two, clips), and a form sheet's four (both
    /// SheetMotionProbe, capture 50951040719).
    static var cornerRadius: CGFloat { PresentedLayer.sheetCornerRadius }

    var body: some View {
        // In the dark a sheet and what is in it are a step lighter than the window (motu's Rooms, run 52219247254: 28 28 30).
        Group { if isForm { formSheet } else { pageSheet } }.transformEnvironment(\.backgroundInfo) { $0.layer = 1 }
    }

    private var formSheet: some View {
        ZStack {
            // The whole window is the sheet's: a touch on the dimmed presenter reaches nothing.
            Color.clear
                .contentShape(Rectangle())
            content
                .presented(dismiss)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .frame(width: PresentedLayer.formSheetSize.width, height: PresentedLayer.formSheetSize.height)
                .background(.background)
                .clipShape(RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous))
                .accessibilityElement(children: .contain)
                .accessibilityAddTraits(.isModal)
                .modifier(SwipedAway(dismiss: dismiss))
        }
        .ignoresSafeArea()
    }

    private var pageSheet: some View {
        PageSheet(content: content, dismiss: dismiss)
    }
}

/// A sheet pulled down goes, unless its content disables that. WIP: it does not follow the finger, and how
/// far is far enough is not measured.
private struct SwipedAway: ViewModifier {
    var dismiss: DismissAction

    @State private var isDisabled = false

    static var distance: CGFloat { 300 }

    func body(content: Content) -> some View {
        content
            .environment(\.sheetPull, SheetPull(isLarger: false, ended: pulled))
            .onPreferenceChange(InteractiveDismissDisabledKey.self) { isDisabled = $0 }
            .gesture(DragGesture().onEnded { pulled(by: $0.translation.height) })
    }

    private func pulled(by distance: CGFloat) {
        if !isDisabled, distance > Self.distance { dismiss() }
    }
}

/// The sheet around a scroll view, which a finger moves in place of what is in it: pulled down from its top (motu's
/// recording of KnotClock, run 51817837496: a sheet that holds a form goes), and pushed up while the sheet can be larger
/// (Apple's documentation of `presentationContentInteraction(_:)`: resizing comes first).
struct SheetPull {
    /// Whether the sheet has a larger height to go to.
    var isLarger: Bool
    /// The finger lifted, so far down from where it began.
    var ended: (CGFloat) -> Void
}

private struct SheetPullKey: EnvironmentKey {
    static var defaultValue: SheetPull? { nil }
}

extension EnvironmentValues {
    var sheetPull: SheetPull? {
        get { self[SheetPullKey.self] }
        set { self[SheetPullKey.self] = newValue }
    }
}

/// A page sheet's outline: its top corners rounded, and open downward past its frame, whose bottom is
/// the safe area's (the sheet itself, and what its content draws there, go on to the window's edge).
struct SheetTopCorners: Shape {
    var radius: CGFloat

    nonisolated func path(in rect: CGRect) -> Path {
        var tall = rect
        tall.size.height += 1000
        return UnevenRoundedRectangle(topLeadingRadius: radius, topTrailingRadius: radius).path(in: tall)
    }
}

// MARK: - Full-screen cover

/// A full-screen cover: the whole window, on the system background (SheetMotionProbe on the iPad,
/// capture 50951040719: the cover's hosting view at 0, 0, 834 × 1210, in no container of its own). Its
/// content keeps the window's safe areas.
struct CoverLayer<Content: View>: View {
    var content: Content
    var dismiss: DismissAction

    var body: some View {
        ZStack {
            Rectangle()
                .fill(.background)
                .ignoresSafeArea()
            content
                .presented(dismiss)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }
}

// MARK: - Popover

/// A popover as an iPad draws it: its content at its own size in a box of corner 13 under the view
/// that presents it, centred on it, and an arrow from the box's top to the middle of that view's
/// bottom edge (SheetMotionProbe on the iPad, capture 50951040719: under a text whose bottom edge is at
/// 73, the popover view at 89, 73, 99 × 102 and its content 13 points lower, in views of corner 13 and
/// a shape mask; the confirmation dialog's under its 834-point-wide presenter, 304 wide, centred at 417).
/// A touch outside it dismisses it. The arrow is 26 points wide, and on an iPhone the box keeps 19 from the window's sides
/// (motu's Smalls, run 52091484155).
struct PopoverLayer<Content: View>: View {
    var content: Content
    var place = PopoverPlace()
    var anchor: CGRect
    var dismiss: DismissAction

    @Environment(\._headlessWindow) private var window
    @Environment(\.horizontalSizeClass) private var sizeClass

    static var cornerRadius: CGFloat { _HeadlessLook.pick(13, glass: 34) }
    static var arrowWidth: CGFloat { 26 }

    var body: some View {
        PopoverLayout(anchor: anchor, isAbove: place.isAbove, safeArea: window?.safeArea ?? EdgeInsets(), margin: sizeClass == .regular ? 0 : 19 + 1.0 / 3) {
            // A touch outside the popover dismisses it.
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture { dismiss() }
                .accessibilityHidden(true)
            PopoverShadow(cornerRadius: Self.cornerRadius).opacity(_HeadlessLook.pick(1, glass: 0.9))
            arrow
            arrow.rotationEffect(.degrees(180))
            content
                .presented(dismiss)
                .fixedSize()
                // No less than 68 points tall on an iPhone.
                .frame(minHeight: sizeClass == .regular ? nil : 68)
                .modifier(PopoverBox(shape: RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)))
                .accessibilityElement(children: .contain)
                .accessibilityAddTraits(.isModal)
        }
        .ignoresSafeArea()
        .transformEnvironment(\.backgroundInfo) { $0.layer = 1 }
    }

    private var arrow: some View {
        PopoverArrow()
            .fill(_HeadlessLook.pick(AnyShapeStyle(.background), glass: AnyShapeStyle(Color(_light: Color(white: 0.965), dark: Color(white: 0.2)))))
            .frame(width: Self.arrowWidth, height: PresentedLayer.popoverArrowHeight)
            .accessibilityHidden(true)
    }
}

private struct PopoverBox<S: Shape>: ViewModifier {
    var shape: S

    func body(content: Content) -> some View {
        if _HeadlessLook.isGlass {
            content.clipShape(shape).background { GlassPane(kind: .alert, shape: shape, hasShadow: false) }
        } else {
            content.background(.background).clipShape(shape)
        }
    }
}

/// Where a popover is attached to the view that presents it, and the edge of that attachment its arrow is at. An edge
/// at a side is taken as no edge said: such a popover is under the view (WIP: not measured).
struct PopoverPlace {
    var anchor: PopoverAttachmentAnchor = .rect(.bounds)
    var edge: Edge?

    var isAbove: Bool { edge == .bottom }

    /// The attachment in the window, `frame` being the view's (a part of it given as a rectangle is not told apart).
    func rect(in frame: CGRect) -> CGRect {
        guard case let .point(unit) = anchor else { return frame }
        return CGRect(x: frame.minX + unit.x * frame.width, y: frame.minY + unit.y * frame.height, width: 0, height: 0)
    }
}

/// What is around a popover, its shadow, its arrow up, its arrow down and its box, in this order: the box centred on the
/// arrow's tip inside the window, on the side of the anchor asked for where it has the room, else on the other.
private struct PopoverLayout: Layout {
    var anchor: CGRect
    var isAbove: Bool
    var safeArea: EdgeInsets
    /// How near the window's sides the box comes.
    var margin: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions(by: .zero)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let box = subviews[4].sizeThatFits(.unspecified), arrow = PresentedLayer.popoverArrowHeight
        let above = anchor.minY - safeArea.top, below = bounds.height - safeArea.bottom - anchor.maxY
        let isAbove = isAbove ? above >= box.height + arrow || above > below : below < box.height + arrow && above > below
        let tip = CGPoint(x: bounds.minX + anchor.midX, y: bounds.minY + (isAbove ? anchor.minY : anchor.maxY))
        let away = CGPoint(x: bounds.minX - 10000, y: bounds.minY)
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
        let x = min(max(tip.x - box.width / 2, bounds.minX + margin), max(bounds.maxX - margin - box.width, bounds.minX + margin))
        var place = CGPoint(x: x, y: isAbove ? tip.y - arrow - box.height : tip.y + arrow)
        // (How iOS 26 has one at a view as large as the page, which has no room beside it, is not measured: over it, no arrow.)
        let isOver = _HeadlessLook.isGlass && (place.y < bounds.minY + safeArea.top || place.y + box.height > bounds.maxY - safeArea.bottom)
        if isOver { place.y = max(bounds.minY + safeArea.top, min(place.y, bounds.maxY - safeArea.bottom - box.height)) }
        // The arrow keeps off the box's corners: an iPhone's is at 36 from the side where its view is nearer than 25
        // (motu's Smalls, run 52091484155: at 36 for a view 16 from it, at the view's own 25 on the other side).
        let from = tip.x - x, near = min(36, box.width / 2)
        let arrowX = x + (from < 25 ? max(from, near) : box.width - from < 24.5 ? min(from, box.width - near) : from)
        subviews[1].place(at: place, proposal: ProposedViewSize(box))
        subviews[2].place(at: isAbove || isOver ? away : CGPoint(x: arrowX, y: tip.y), anchor: .top, proposal: .unspecified)
        subviews[3].place(at: isAbove && !isOver ? CGPoint(x: arrowX, y: tip.y) : away, anchor: .bottom, proposal: .unspecified)
        subviews[4].place(at: place, proposal: ProposedViewSize(box))
    }
}

/// What a popover throws around it: as dark at its edge whatever its size, black at 21 of 255, and gone 128 points from
/// it (an iPhone's, over white, motu's Smalls, run 52091484155). A side is one gradient, a corner another, the box over
/// what they leave between them.
private struct PopoverShadow: View {
    var cornerRadius: CGFloat

    private static let reach: CGFloat = 128

    /// The darkness every 16 points away from the edge, of 255.
    private static let darkness: [Double] = [21, 17, 13.3, 11, 9, 7.4, 6, 5, 4, 2.9, 2, 1.4, 1, 0.5, 0]
    private static let at: [CGFloat] = [0, 16, 32, 40, 48, 56, 64, 72, 80, 88, 96, 104, 112, 120, 128]

    private func gradient(from start: CGFloat) -> Gradient {
        Gradient(stops: zip(Self.at, Self.darkness).map {
            Gradient.Stop(color: .black.opacity($1 / 255), location: (start + $0) / (start + Self.reach))
        })
    }

    private func corner(_ center: UnitPoint) -> some View {
        RadialGradient(gradient: gradient(from: cornerRadius), center: center, startRadius: 0, endRadius: cornerRadius + Self.reach)
            .frame(width: cornerRadius + Self.reach, height: cornerRadius + Self.reach)
    }

    private func side(_ start: UnitPoint, _ end: UnitPoint) -> some View {
        LinearGradient(gradient: gradient(from: cornerRadius), startPoint: start, endPoint: end)
    }

    var body: some View {
        let edge = cornerRadius + Self.reach
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                corner(.bottomTrailing)
                side(.bottom, .top).frame(height: edge)
                corner(.bottomLeading)
            }
            HStack(spacing: 0) {
                side(.trailing, .leading).frame(width: edge)
                Color.clear
                side(.leading, .trailing).frame(width: edge)
            }
            HStack(spacing: 0) {
                corner(.topTrailing)
                side(.top, .bottom).frame(height: edge)
                corner(.topLeading)
            }
        }
        .padding(-Self.reach)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A popover's arrow: a triangle from its bottom edge to the middle of its top.
private struct PopoverArrow: Shape {
    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

// MARK: - Confirmation dialog

/// A confirmation dialog as an iPad draws it: a popover 304 points wide, its title (semibold) and
/// message in the footnote font over its actions, each 57 points tall under a hairline, in the title 3
/// font; its cancel action is not drawn, a touch outside dismissing it (SheetMotionProbe on the iPad,
/// capture 50951040719: a 304 × 192 dialog, the title 14.5 points from its top, the message 6 under the
/// title, the actions from 77; "Cancel" absent). The actions' colours are the tint and, destroying, red
/// (UIAlertController's action styles), not measured.
struct DialogPopoverLayer: View {
    var title: Text?
    var message: AnyView?
    var actions: AnyView
    var anchor: CGRect
    var dismiss: DismissAction

    static var width: CGFloat { 304 }

    var body: some View {
        PopoverLayer(content: list, anchor: anchor, dismiss: dismiss)
    }

    private var list: some View {
        VStack(spacing: 0) {
            if title != nil || message != nil {
                VStack(spacing: 6) {
                    if let title { title.font(.footnote.weight(.semibold)) }
                    if let message { message.font(.footnote.inLabel) }
                }
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16)
                .padding(.top, 14.5)
                .padding(.bottom, 24.5)
                .frame(maxWidth: .infinity)
            }
            actions
                .buttonStyle(DialogButtonStyle(dismiss: dismiss))
                .environment(\.afterButtonAction, dismiss)
        }
        .frame(width: Self.width)
    }
}

/// A dialog's action: under a hairline, 57 points tall; its cancel action not drawn, but told
/// (DialogHasCancelKey).
private struct DialogButtonStyle: PrimitiveButtonStyle {
    var dismiss: DismissAction

    static var height: CGFloat { 57 }

    func makeBody(configuration: Configuration) -> some View {
        let role = configuration.role
        if role != .cancel {
            VStack(spacing: 0) {
                AlertHairline(axis: .horizontal)
                Button {
                    configuration.trigger()
                    dismiss()
                } label: {
                    configuration.label
                        .font(.title3)
                        .foregroundStyle(role == .destructive ? AnyShapeStyle(Color.red) : AnyShapeStyle(.tint))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, minHeight: Self.height)
                        .contentShape(Rectangle())
                }
                .buttonStyle(AlertButtonLook())
            }
        } else {
            Color.clear
                .frame(width: 0, height: 0)
                .preference(key: DialogHasCancelKey.self, value: true)
        }
    }
}

/// A confirmation dialog as an iPhone draws it: at the window's bottom, a card with its title (semibold)
/// and message in the footnote font over its actions, each 57 points tall under a hairline, in the
/// title 3 font, and 8 points under it a second card with its cancel action, semibold, on white; both of
/// corner 13, 8 points from the window's sides, the lower one resting on the bottom safe area
/// (SheetMotionProbe, capture 50951040719: in a 402 × 874 window with a 34-point bottom safe area, the
/// upper card at 8, 583.33, 386 × 191.67, its title 14.33 points from its top, the message 6 under the
/// title, the actions from 77; the cancel card at 8, 783, 386 × 57). Without a cancel action it has the
/// standard one, as documented. A title without a message is in the regular weight and as far from the
/// first action as from the top (motu's recording of Expenso, run 51371440023: "Select an option" 14.67 under
/// the card's top, the first action from 44.33). The upper card's colour (a blur), and its actions', are the
/// alert's, not measured.
struct ActionSheetLayer: View {
    var title: Text?
    var message: AnyView?
    var actions: AnyView
    var dismiss: DismissAction

    static var margin: CGFloat { 8 }
    static var cornerRadius: CGFloat { 13 }

    @Environment(\.displayScale)
    private var scale

    @State
    private var hasCancel = false

    private var hasHeader: Bool { title != nil || message != nil }

    var body: some View {
        let card = RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
        VStack(spacing: Self.margin) {
            VStack(spacing: 0) {
                if hasHeader {
                    VStack(spacing: 6) {
                        if let title { title.font(.footnote.weight(message == nil ? .regular : .semibold)) }
                        if let message { message.font(.footnote.inLabel) }
                    }
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 16)
                    .padding(.top, 43.0 / 3)
                    .padding(.bottom, message == nil ? 43.0 / 3 : 74.0 / 3)
                    .frame(maxWidth: .infinity)
                }
                actions
                    .buttonStyle(DialogButtonStyle(dismiss: dismiss))
                    .environment(\.afterButtonAction, dismiss)
            }
            // Without a header the first action has no hairline over it: it is clipped away.
            .padding(.top, hasHeader ? 0 : -1 / max(scale, 1))
            .background { Color(_light: Color(white: 0.95, opacity: 0.94), dark: Color(white: 34.0 / 255, opacity: 0.94)) }
            .clipShape(card)
            // The cancel action's place: which action it is, only the actions' own styles know.
            Color.clear
                .frame(height: DialogButtonStyle.height)
        }
        .onPreferenceChange(DialogHasCancelKey.self) { hasCancel = $0 }
        .transformPreference(DialogHasCancelKey.self) { $0 = false }
        .overlay(alignment: .bottom) {
            Group {
                if hasCancel {
                    // Every action again, only the cancel one drawn.
                    VStack(spacing: 0) { actions }
                } else {
                    Button("Cancel", role: .cancel) {}
                }
            }
            .buttonStyle(DialogCancelStyle(dismiss: dismiss))
            .environment(\.afterButtonAction, dismiss)
            .background { Color(_light: .white, dark: Color(red: 44.0 / 255, green: 44.0 / 255, blue: 46.0 / 255)) }
            .clipShape(card)
        }
        .padding(.horizontal, Self.margin)
        .environment(\.isPresented, true)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }
}

/// The presenter dimmed under an action sheet: a touch there, around the sheet, dismisses it.
private struct ActionSheetDimming: View {
    var dismiss: DismissAction

    var body: some View {
        PresentedLayer.dimming
            .ignoresSafeArea()
            .contentShape(Rectangle())
            .onTapGesture { dismiss() }
            .accessibilityHidden(true)
    }
}

/// Whether a dialog's actions have a cancel one.
private struct DialogHasCancelKey: PreferenceKey {
    static var defaultValue: Bool { false }

    static func reduce(value: inout Bool, nextValue: () -> Bool) {
        value = value || nextValue()
    }
}

/// An action sheet's cancel action, on the card of its own; the others not drawn.
private struct DialogCancelStyle: PrimitiveButtonStyle {
    var dismiss: DismissAction

    func makeBody(configuration: Configuration) -> some View {
        if configuration.role == .cancel {
            Button {
                configuration.trigger()
                dismiss()
            } label: {
                configuration.label
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.tint)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, minHeight: DialogButtonStyle.height)
                    .contentShape(Rectangle())
            }
            .buttonStyle(AlertButtonLook())
        }
    }
}

// MARK: - Glass alerts and dialogs

/// What an alert and a dialog of iOS 26 say over their buttons, and these, all capsules 48 high (TwentySix, ios-apps-26 run
/// 53256070733: an alert of 320 by 264, its title 30 in and 22 down, at the leading side, the message 7 under it, the first
/// button 20 under that, 16 in, 8 from the next; a dialog of 240 by 180, its title in the middle).
private struct GlassAlertContent: View {
    var title: Text?
    var message: AnyView?
    var actions: AnyView
    var isDialog = false
    var dismiss: DismissAction

    static let side: CGFloat = 16

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if title != nil || message != nil {
                VStack(alignment: isDialog ? .center : .leading, spacing: 7) {
                    if let title { title.font(isDialog && message == nil ? .body : .headline) }
                    if let message { message.font(.subheadline.inLabel).foregroundStyle(title == nil ? .primary : .secondary) }
                }
                .multilineTextAlignment(isDialog ? .center : .leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 14)
                .padding(.top, 6)
                .padding(.bottom, isDialog && message == nil ? 18 : 20 + 1.0 / 3)
                .frame(maxWidth: .infinity, alignment: isDialog ? .center : .leading)
            }
            AlertButtons(actions: AnyView(
                actions
                    .buttonStyle(AlertButtonStyle(dismiss: dismiss, isDialog: isDialog))
                    .textFieldStyle(AlertFieldStyle())
                    .environment(\.afterButtonAction, dismiss)
            ), isDialog: isDialog)
        }
        .padding(Self.side)
    }
}

/// A confirmation dialog of iOS 26: in a popover 240 wide at its view, its cancel action not in it.
struct GlassDialog: View {
    var title: Text?
    var message: AnyView?
    var actions: AnyView
    var anchor: CGRect
    var dismiss: DismissAction

    var body: some View {
        PopoverLayer(
            content: GlassAlertContent(title: title, message: message, actions: actions, isDialog: true, dismiss: dismiss).frame(width: 240),
            place: PopoverPlace(edge: .bottom), anchor: anchor, dismiss: dismiss
        )
    }
}

// MARK: - Alert

/// An alert as an iPhone draws it: the window dimmed, and centered over it a 270-point card with its
/// title and message over its buttons (SheetMotionProbe, capture 50736231446: an alert with a title,
/// a one-line message and one button rests at 66, 389, 270 × 124.33 in a 402 × 874 window).
struct AlertLayer: View {
    var title: Text
    var message: AnyView?
    var actions: AnyView
    var dismiss: DismissAction

    var body: some View {
        ZStack {
            // Dims the window, and takes every touch outside the alert.
            PresentedLayer.dimming
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .accessibilityHidden(true)
            if _HeadlessLook.isGlass {
                let shape = RoundedRectangle(cornerRadius: 36.4, style: .continuous)
                GlassAlertContent(title: title, message: message, actions: actions, dismiss: dismiss)
                    .frame(width: 320)
                    .clipShape(shape)
                    .background { GlassPane(kind: .alert, shape: shape) }
                    .accessibilityElement(children: .contain)
            } else {
            VStack(spacing: 0) {
                VStack(spacing: 2) {
                    title
                        .font(.headline)
                    if let message {
                        message
                            .font(.footnote.inLabel)
                    }
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16)
                .padding(.vertical, 20)
                .frame(maxWidth: .infinity)
                // Styled before they are split into buttons: a subview keeps what its own view was given.
                AlertButtons(actions: AnyView(
                    actions
                        .buttonStyle(AlertButtonStyle(dismiss: dismiss))
                        .textFieldStyle(AlertFieldStyle())
                        .environment(\.afterButtonAction, dismiss)
                ))
            }
            .frame(width: 270)
            // The oracle's alert view: corner 13, continuous; what is under it blurred and tinted (motu's recordings of
            // pwnagotchi and TrelloClone, run 51589440962: 240 over 204, and 212 217 214 over a picture of 88 102 100).
            .background {
                ZStack {
                    BackdropView(effect: BackdropEffect(color: .clear, filters: [.blur(BlurStyle(radius: 30, isOpaque: true))]))
                    Color(_light: Color(red: 251.0 / 255, green: 251.0 / 255, blue: 251.0 / 255, opacity: 0.76), dark: Color(white: 39.0 / 255, opacity: 0.82))
                }
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                .accessibilityHidden(true)
            }
            .accessibilityElement(children: .contain)
            }
        }
        .environment(\.isPresented, true)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }
}

/// An alert's text field, which is not one of its buttons: between them and the message, 34.33 points tall and
/// 15 from the card's edges, white in a hairline, its text 7.33 in (motu's recording of github-contributions, run
/// 51463261083: the card at 66, the field from 81 to 321 and from 294.67 to 329, the buttons from 341.33).
private struct AlertFieldStyle: TextFieldStyle {
    @MainActor
    @preconcurrency
    func _body(configuration: TextField<Self._Label>) -> some View {
        configuration
            .padding(.horizontal, 7 + 1.0 / 3)
            .frame(height: 34 + 1.0 / 3)
            .background {
                RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color(_light: .white, dark: Color(red: 28.0 / 255, green: 28.0 / 255, blue: 30.0 / 255)))
                RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Color(_light: Color(white: 0, opacity: 0.25), dark: Color(white: 1, opacity: 0.2)), lineWidth: 1.0 / 3)
            }
            .padding(.horizontal, _HeadlessLook.pick(15, glass: 0))
            .containerValue(\.alertAction, .field)
            // The first field has the keyboard as the alert comes (the same recording).
            .environment(\.headlessEditsAtOnce, true)
    }
}

/// What an alert's action is, as its style says.
enum AlertAction { case button, cancel, field }

private struct AlertActionKey: ContainerValueKey {
    static var defaultValue: AlertAction { .button }
}

extension ContainerValues {
    fileprivate var alertAction: AlertAction {
        get { self[AlertActionKey.self] }
        set { self[AlertActionKey.self] = newValue }
    }
}

/// An alert's text fields, then its buttons: two side by side, any other number stacked, each under a hairline.
/// The one that cancels is first of two (the same recording: "Cancel" at 66, "Add" at 201.33, though "Add"
/// comes first in the app).
private struct AlertButtons: View {
    var actions: AnyView
    var isDialog = false

    var body: some View {
        Group(subviews: actions) { actions in
            let fields = actions.filter { $0.containerValues.alertAction == .field }
            let buttons = Self.ordered(actions.filter { $0.containerValues.alertAction != .field })
            if !fields.isEmpty {
                VStack(spacing: 0) { ForEach(fields) { $0 } }
                    .padding(.bottom, 12)
            }
            if _HeadlessLook.isGlass {
                // Two are side by side here too, in an alert (not measured).
                let shown = isDialog ? buttons.filter { $0.containerValues.alertAction != .cancel } : buttons
                let row = !isDialog && buttons.count == 2 ? AnyLayout(HStackLayout(spacing: 8)) : AnyLayout(VStackLayout(spacing: 8))
                row {
                    if buttons.isEmpty { Button("OK") {} } else { ForEach(shown) { $0 } }
                }
            } else if buttons.isEmpty {
                Button("OK") {}
            } else if buttons.count == 2 {
                VStack(spacing: 0) {
                    AlertHairline(axis: .horizontal)
                    HStack(spacing: 0) {
                        buttons[0]
                        AlertHairline(axis: .vertical)
                        buttons[1]
                    }
                    // The line between them is as tall as they are, not as the window.
                    .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                VStack(spacing: 0) {
                    ForEach(buttons) { button in
                        AlertHairline(axis: .horizontal)
                        button
                    }
                }
            }
        }
    }
}

extension AlertButtons {
    private static func ordered(_ buttons: [Subview]) -> [Subview] {
        guard buttons.count == 2, buttons[1].containerValues.alertAction == .cancel else { return buttons }
        return buttons.reversed()
    }
}

private struct AlertHairline: View {
    var axis: Axis

    @Environment(\.displayScale)
    private var scale

    var body: some View {
        let width = 1 / max(scale, 1)
        Color(_light: Color(white: 0, opacity: 0.2), dark: Color(white: 1, opacity: 0.15))
            .frame(width: axis == .vertical ? width : nil, height: axis == .horizontal ? width : nil)
    }
}

/// An alert's button: 44 points tall, its label in the body font and the tint, bold when it cancels,
/// red when it destroys; tapped (or pressed by a screen reader), it acts and dismisses the alert.
private struct AlertButtonStyle: PrimitiveButtonStyle {
    var dismiss: DismissAction
    var isDialog = false

    func makeBody(configuration: Configuration) -> some View {
        let role = configuration.role
        Button {
            configuration.trigger()
            dismiss()
        } label: {
            if _HeadlessLook.isGlass {
                configuration.label
                    .font(.body.weight(.medium))
                    .foregroundStyle(role == .destructive ? Color.red : Color.primary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .contentShape(Capsule())
            } else {
                configuration.label
                    .font(role == .cancel ? .body.weight(.semibold) : .body)
                    .foregroundStyle(role == .destructive ? AnyShapeStyle(Color.red) : AnyShapeStyle(.tint))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
        }
        .buttonStyle(AlertButtonLook(isGlass: _HeadlessLook.isGlass))
        .containerValue(\.alertAction, role == .cancel ? .cancel : .button)
    }
}

/// The label as it is, and a light gray behind it while pressed.
private struct AlertButtonLook: ButtonStyle {
    var isGlass = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background {
                if isGlass { Capsule(style: .continuous).fill(Color(_light: Color(white: 0, opacity: 0.12), dark: Color(white: 1, opacity: 0.12))) }
            }
            .background(configuration.isPressed ? Color(_light: Color(white: 0, opacity: 0.08), dark: Color(white: 1, opacity: 0.1)) : Color.clear)
    }
}

extension Alert {
    /// The alert as an alert's title, message and buttons are drawn.
    func layer(dismiss: DismissAction) -> AnyView {
        let buttons = [primaryButton] + (secondaryButton.map { [$0] } ?? [])
        return AnyView(AlertLayer(
            title: title,
            message: message.map { AnyView($0) },
            actions: AnyView(AlertLegacyButtons(buttons: buttons)),
            dismiss: dismiss
        ))
    }
}

/// An `Alert`'s buttons, as an alert's actions.
struct AlertLegacyButtons: View {
    var buttons: [Alert.Button]

    var body: some View {
        ForEach(Array(buttons.enumerated()), id: \.offset) { _, button in
            let action = button.action
            Button(role: button.role, action: { action?() }, label: { button.label })
        }
    }
}

extension Alert.Button {
    var role: ButtonRole? {
        switch style {
        case .default: nil
        case .cancel: .cancel
        case .destructive: .destructive
        }
    }
}

private struct AfterButtonActionKey: EnvironmentKey {
    static var defaultValue: DismissAction? { nil }
}

extension EnvironmentValues {
    /// What a button's action is followed by: an alert's buttons dismiss it, whichever way they are
    /// pressed.
    var afterButtonAction: DismissAction? {
        get { self[AfterButtonActionKey.self] }
        set { self[AfterButtonActionKey.self] = newValue }
    }
}
