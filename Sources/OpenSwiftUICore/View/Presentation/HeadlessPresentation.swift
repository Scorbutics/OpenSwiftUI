//
//  HeadlessPresentation.swift
//  OpenSwiftUICore
//
//  Status: WIP. Where a headless renderer draws what a view presents (a sheet, an alert): over the
//  whole window, as UIKit presents a view controller over the root one, wherever in the hierarchy the
//  modifier that presents it is. The presentation modifiers (OpenSwiftUI's sheet and alert) say what
//  they present with `PresentedLayersKey`; the root draws each layer, slides or fades it in and out,
//  and, under a sheet, makes the presenter recede, with the motion the oracle's are measured to have
//  (motu's SheetMotionProbe).

package import Foundation
package import OpenCoreGraphicsShims

/// One view presented over the window.
package struct PresentedLayer: Identifiable, Equatable {
    package enum Kind: Equatable {
        /// A page sheet: it slides up from the bottom edge and the presenter recedes behind it.
        case sheet
        /// An alert: it fades in growing smaller (from 1.2 times its size) and fades out as it is.
        case alert
        /// A form sheet, as an iPad (a regular width) presents a sheet: a card in the middle of the
        /// window that slides up from the bottom edge over the dimmed presenter, which stays.
        case formSheet
        /// A full-screen cover: it slides up from the bottom edge by the window's height.
        case cover
        /// A popover (and an iPad's confirmation dialog): it grows from its arrow's tip, under the
        /// view that presents it (`anchor`), and shrinks back to it.
        case popover
        /// What a compact date picker opens: it comes and goes as a popover does, and what is behind it keeps its tint.
        case card
        /// An iPhone's confirmation dialog (an action sheet): a card that slides up from the bottom edge
        /// over the dimmed presenter, which stays. Its view is as large as the card.
        case actionSheet
        /// A context menu around the view it is of (`anchor`): it fades in and out.
        case contextMenu
        /// The keyboard: it slides up from the bottom edge, over everything, and what is edited keeps clear of
        /// it. Its height is its `anchor`'s.
        case keyboard
    }

    /// Who presents it (each presenting modifier's own id), the same for as long as it is presented.
    package var id: Int
    package var kind: Kind
    /// Changes each time the presenter draws it anew, so its content follows the presenter's state.
    package var version: Int
    package var view: AnyView
    /// Where the view that presents it is in the window: what a popover points at.
    package var anchor: CGRect
    /// What dims the presenter around an action sheet, and takes the touches there: faded in and out
    /// while the sheet slides.
    package var dimming: AnyView?

    package init(
        id: Int, kind: Kind, version: Int, view: AnyView, anchor: CGRect = .zero,
        dimming: AnyView? = nil
    ) {
        self.id = id
        self.kind = kind
        self.version = version
        self.view = view
        self.anchor = anchor
        self.dimming = dimming
    }

    package static func == (lhs: PresentedLayer, rhs: PresentedLayer) -> Bool {
        lhs.id == rhs.id && lhs.kind == rhs.kind && lhs.version == rhs.version
    }

    /// How a sheet slides in and out, and the presenter recedes: the oracle's presentation moves the
    /// sheet, and scales the presenter, on the navigation controller's spring (stiffness 1000, mass 3:
    /// a response of 2π·√(3/1000) = 0.344 s), and the positions sampled each frame fit a critically
    /// damped spring of response 0.340 (sheet in), 0.338 (presenter) and 0.346 (sheet out), within
    /// 0.25 % (SheetMotionProbe, capture 50736231446).
    package static let sheetAnimation = Animation.spring(response: 2 * .pi * (3.0 / 1000).squareRoot(), dampingFraction: 1)

    /// How an alert, and the dimming under it, come and go: the oracle's animations are springs of
    /// stiffness 522.35, damping 45.71 and mass 1, a critically damped spring (45.71 = 2·√522.35) of
    /// response 2π/√522.35 = 0.275 s, in and out alike (SheetMotionProbe, capture 50736231446).
    /// How far under the window's top safe area a page sheet's top rests (SheetMotionProbe, capture
    /// 50736231446: at 72 under a 62-point safe area).
    /// (iOS 26, motu's TwentySix, ios-apps-26 run 53256070733: at 62, its corners 38.5, what is behind it where it was.)
    package static var sheetTopGap: CGFloat { _HeadlessLook.pick(10, glass: 0) }
    package static var sheetCornerRadius: CGFloat { _HeadlessLook.pick(10, glass: 38.5) }

    package static let alertAnimation = Animation.spring(response: 2 * .pi / (522.35).squareRoot(), dampingFraction: 1)

    /// An iPad's form sheet: 580 × 640 points in the middle of an 834 × 1210 window, all four corners
    /// rounded to 10, continuous (SheetMotionProbe on the iPad Pro 11-inch, capture 50951040719: its
    /// view at 127, 285, 580 × 640, in four clipping views of corner 10), over the window dimmed by black
    /// at 20 % (the dimming layer's background, animated from clear on the sheet's spring).
    package static let formSheetSize = CGSize(width: 580, height: 640)
    package static let formSheetDimming: Double = 0.2

    /// How dark the presenter is under an iPhone's confirmation dialog: black at 20 %, faded in and out on
    /// the alert's spring, as the dialog slides on it (SheetMotionProbe, capture 50951040719: the dimming
    /// layer's opacity, and the dialog's position, on stiffness 522.35, damping 45.71 and mass 1).
    package static let actionSheetDimming: Double = 0.2

    /// What an alert and an action sheet dim the window with: darker in the dark, as a sheet does (motu's Night, run
    /// 52224904988: 28 to 15 under an alert, to 20 under a sheet).
    package static var dimming: Color { Color(_light: .black.opacity(actionSheetDimming), dark: .black.opacity(0.48)) }
    static var sheetDimming: Color { Color(_light: .black.opacity(_HeadlessLook.pick(0.12, glass: 0.2)), dark: .black.opacity(_HeadlessLook.pick(0.29, glass: 0.48))) }

    /// How a popover comes and goes: its layers grow from scale 0.01 at its arrow's tip, and fade in,
    /// on a spring of stiffness 331.90, damping 29.15 and mass 1 (a response of 2π/√331.90 = 0.345 s,
    /// damping ratio 0.80); they shrink back to it and fade out on stiffness 283.97 and damping 28.65
    /// (0.373 s, 0.85) (SheetMotionProbe on the iPad, capture 50951040719: the popover's and the iPad
    /// confirmation dialog's animations).
    package static let popoverIn = Animation.spring(
        response: 2 * .pi / (331.90).squareRoot(), dampingFraction: 29.15 / (2 * (331.90).squareRoot()))
    package static let popoverOut = Animation.spring(
        response: 2 * .pi / (283.97).squareRoot(), dampingFraction: 28.65 / (2 * (283.97).squareRoot()))
    /// How far a popover's arrow reaches out of its box: the box's top 13 points under the tip (the
    /// oracle's popover view begins at the tip, its content and corner 13 points lower).
    package static let popoverArrowHeight: CGFloat = 13

    /// Where a popover's arrow points: the middle of its anchor's bottom edge.
    package var arrowTip: CGPoint { CGPoint(x: anchor.midX, y: anchor.maxY) }
}

/// What the views under the root present, in the order they are in the hierarchy.
/// A sheet that is not full height: what is under it stays where it is, dimmed or not.
package struct LowSheet: Equatable {
    package var height: CGFloat
    package var isDimming: Bool

    package init(height: CGFloat, isDimming: Bool) {
        self.height = height
        self.isDimming = isDimming
    }
}

package struct LowSheetKey: PreferenceKey {
    package static var defaultValue: LowSheet? { nil }

    package static func reduce(value: inout LowSheet?, nextValue: () -> LowSheet?) { value = value ?? nextValue() }
}

package struct PresentedLayersKey: PreferenceKey {
    package static var defaultValue: [PresentedLayer] { [] }

    package static func reduce(value: inout [PresentedLayer], nextValue: () -> [PresentedLayer]) {
        value.append(contentsOf: nextValue())
    }
}

@MainActor
package enum PresentedLayerIDs {
    private static var last = 0
    private static var lastVersion = 0

    package static func next() -> Int {
        last += 1
        return last
    }

    package static func nextVersion() -> Int {
        lastVersion += 1
        return lastVersion
    }
}

/// A toolbar at the window's bottom: the bottom items of a toolbar that is in no navigation (motu's Tenths, ios-apps run
/// 53030289505: around a stack, tabs or a plain view, 49 points over the home bar, and all of the app keeps clear of it).
package struct HeadlessWindowBar: Equatable {
    package static let height: CGFloat = 49

    package var view: AnyView
    package var version: Int

    package init(view: AnyView, version: Int) {
        self.view = view
        self.version = version
    }

    package static func == (lhs: HeadlessWindowBar, rhs: HeadlessWindowBar) -> Bool { lhs.version == rhs.version }
}

package struct HeadlessWindowBarKey: PreferenceKey {
    package static var defaultValue: HeadlessWindowBar? { nil }

    package static func reduce(value: inout HeadlessWindowBar?, nextValue: () -> HeadlessWindowBar?) { value = value ?? nextValue() }
}

/// The app over the window's own bottom bar: to what is in it, that is as the home bar is.
private struct OverWindowBar: ViewModifier {
    var bar: HeadlessWindowBar?

    func body(content: Content) -> some View {
        let height = bar == nil ? 0 : HeadlessWindowBar.height
        let insets = EdgeInsets(top: 0, leading: 0, bottom: height, trailing: 0)
        // The app stays the same one as the bar comes and goes; where it can be drawn once and done, it is as it was.
        if HeadlessKeyboard.isShown || bar != nil {
            content
                .transformEnvironment(\._headlessWindow) { $0?.safeArea.bottom += height }
                .padding(insets)
                .modifier(_SafeAreaInsetsModifier(elements: [.init(regions: .container, insets: insets)]))
                .overlay(alignment: .bottom) { bar?.view.frame(height: height) }
        } else {
            content
        }
    }
}

/// A headless renderer's root: the app, and over it what it presents.
package struct HeadlessPresentationRoot: View {
    package var content: AnyView
    /// The window's size and top safe area: a receded presenter's top meets the safe area, and a sheet
    /// comes up from the window's bottom.
    package var window: CGSize
    package var topInset: CGFloat
    package var bottomInset: CGFloat

    @State
    private var layers: [PresentedLayer] = []

    /// Where the app's root view is in the window, which the presenter recedes from.
    @State
    private var presenterFrame: CGRect = .zero

    @State
    private var lowSheets: [Int: LowSheet] = [:]

    @State
    private var bar: HeadlessWindowBar?

    package init(content: AnyView, window: CGSize, topInset: CGFloat, bottomInset: CGFloat = 0) {
        self.content = content
        self.window = window
        self.topInset = topInset
        self.bottomInset = bottomInset
    }

    package var body: some View {
        let isCovered = layers.contains { $0.kind == .sheet && lowSheets[$0.id] == nil }
        let isReceded = isCovered && !_HeadlessLook.isGlass
        let isDimmed = isCovered || layers.contains { $0.kind == .sheet && lowSheets[$0.id]?.isDimming == true }
        let isTintDimmed = isDimmed || layers.contains { [.alert, .actionSheet, .formSheet, .popover].contains($0.kind) && !(_HeadlessLook.isGlass && $0.kind == .popover) }
        let keyboard = layers.last { $0.kind == .keyboard }
        // What is over the app, where the field is: only that moves for the keyboard (the oracle, motu's
        // recording of github-contributions, run 51463261083: an alert's field; the page under it stays).
        let top = layers.last { $0.kind != .keyboard }?.id
        ZStack {
            // What is seen around the presenter once it recedes: the window's own black.
            if isReceded {
                Color.black
                    .ignoresSafeArea()
                // The presenter's own background goes back with it, where the app paints none (the oracle, motu's
                // recording of dime, run 51396649769: 10 points of it, dimmed, over the sheet).
                PresenterPage(window: window, origin: CGPoint(x: 0, y: topInset))
                    .fill(.background)
                    .transition(.modifier(
                        active: PresenterRecede(amount: 0, origin: CGPoint(x: 0, y: topInset), windowWidth: window.width, top: topInset),
                        identity: PresenterRecede(amount: 1, origin: CGPoint(x: 0, y: topInset), windowWidth: window.width, top: topInset)
                    ))
            }
            // Each layer takes every touch in the window and is modal to a screen reader, so the
            // presenter under it is neither touched nor read (PresentationLayers.swift).
            // Receded, its corners are rounded to 10 points (the oracle's presenter layer: corner 10),
            // and it is dimmed by black at 12 % (the dimming view over it: rgba(0, 0, 0, 0.12)).
            avoidingKeyboard(content, isOver: top == nil)
                .modifier(OverWindowBar(bar: bar))
                .onPreferenceChange(HeadlessWindowBarKey.self) { bar = $0 }
                .environment(\.isTintDimmed, isTintDimmed)
                .overlay {
                    if isReceded {
                        PresenterPage(window: window, origin: presenterFrame.origin, isAround: true)
                            .fill(Color.black, style: FillStyle(eoFill: true))
                            .transition(.opacity)
                    }
                }
                .modifier(PresenterRecede(
                    amount: isReceded ? 1 : 0,
                    origin: presenterFrame.origin,
                    windowWidth: window.width,
                    top: topInset
                ))
                .background(GeometryReader { proxy in
                    Color.clear.preference(key: PresenterFrameKey.self, value: proxy.frame(in: .global))
                })
            if isDimmed {
                PresentedLayer.sheetDimming
                    .ignoresSafeArea()
                    .transition(.opacity)
            }
            // Under a form sheet the presenter stays, dimmed.
            if layers.contains(where: { $0.kind == .formSheet }) {
                Color.black.opacity(PresentedLayer.formSheetDimming)
                    .ignoresSafeArea()
                    .transition(.opacity)
            }
            ForEach(layers.filter { $0.kind != .actionSheet && $0.kind != .keyboard }) { layer in
                avoidingKeyboard(layer.view, isOver: top == layer.id)
                    .modifier(PreferredColorSchemeFollower())
                    .onPreferenceChange(LowSheetKey.self) { low in withAnimation(PresentedLayer.sheetAnimation) { lowSheets[layer.id] = low } }
                    .transformPreference(LowSheetKey.self) { $0 = nil }
                    .transition(transition(layer))
                    .zIndex(1)
            }
            // An action sheet, over whatever presents it, dims it all.
            if let dimming = layers.last(where: { $0.kind == .actionSheet })?.dimming {
                dimming
                    .transition(.opacity)
                    .zIndex(2)
            }
            // Its card rests on the bottom safe area: the slide needs the card's own height, so the
            // layer is as large as the card and this places it.
            ZStack(alignment: .bottom) {
                ForEach(layers.filter { $0.kind == .actionSheet }) { layer in
                    layer.view.transition(transition(layer))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .zIndex(3)
            if let keyboard {
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    keyboard.view.frame(height: keyboard.anchor.height)
                }
                .ignoresSafeArea()
                // The window's, however large a page makes itself (LucyPlanner's of 1,100 points, motu's ios-apps run
                // 52938910073).
                .frame(width: window.width, height: max(0, window.height - topInset - bottomInset))
                .transition(.modifier(active: SheetSlide(offset: keyboard.anchor.height), identity: SheetSlide(offset: 0)))
                .zIndex(4)
            }
        }
        .modifier(PreferredColorSchemeFollower(isWindow: true))
        .onPreferenceChange(PresenterFrameKey.self) { presenterFrame = $0 }
        .onPreferenceChange(PresentedLayersKey.self) { presented in
            let added = presented.filter { layer in !layers.contains { $0.id == layer.id } }
            let removed = layers.filter { layer in !presented.contains { $0.id == layer.id } }
            let moving = added + removed
            if moving.isEmpty {
                layers = presented
            } else {
                // UIKit animates a presentation whatever transaction presented it.
                let animation: Animation
                if moving.contains(where: { [.sheet, .formSheet, .cover, .keyboard].contains($0.kind) }) {
                    animation = PresentedLayer.sheetAnimation
                } else if moving.contains(where: { [.popover, .card].contains($0.kind) }) {
                    animation = added.isEmpty ? PresentedLayer.popoverOut : PresentedLayer.popoverIn
                } else {
                    animation = PresentedLayer.alertAnimation
                }
                withAnimation(animation) { layers = presented }
            }
        }
        .transformPreference(PresentedLayersKey.self) { $0 = [] }
        .transformPreference(HeadlessWindowBarKey.self) { $0 = nil }
        .transformPreference(PresenterFrameKey.self) { $0 = .zero }
    }

    /// A view, clear of the keyboard when that is over it.
    @ViewBuilder
    private func avoidingKeyboard(_ view: AnyView, isOver: Bool) -> some View {
        if HeadlessKeyboard.isShown {
            let height = isOver ? layers.last { $0.kind == .keyboard }?.anchor.height ?? 0 : 0
            view
                .environment(\.headlessKeyboard, HeadlessKeyboard(height: height, windowBottom: bottomInset))
                .headlessKeyboardInset(height - bottomInset)
        } else {
            view
        }
    }

    private func transition(_ layer: PresentedLayer) -> AnyTransition {
        switch layer.kind {
        case .sheet:
            // Down by the sheet's own height: its top from the window's bottom edge.
            let height = lowSheets[layer.id].map { $0.height + bottomInset } ?? window.height - (topInset + PresentedLayer.sheetTopGap)
            return .modifier(active: SheetSlide(offset: height), identity: SheetSlide(offset: 0))
        case .formSheet:
            // Its top from the window's bottom edge (the oracle: from 925 below where it rests, at 285
            // in a 1210-point window).
            let top = (window.height - PresentedLayer.formSheetSize.height) / 2
            return .modifier(active: SheetSlide(offset: window.height - top), identity: SheetSlide(offset: 0))
        case .cover:
            // The oracle's cover: from {0, 1210} in a 1210-point window.
            return .modifier(active: SheetSlide(offset: window.height), identity: SheetSlide(offset: 0))
        case .keyboard:
            return .identity
        case .contextMenu:
            return .opacity
        case .actionSheet:
            // Down by its own height and the safe area under it: its top from the window's bottom edge
            // (the oracle: from 290.67 below where it rests, 256.67 tall over a 34-point safe area).
            return .modifier(
                active: ActionSheetSlide(amount: 1, below: bottomInset),
                identity: ActionSheetSlide(amount: 0, below: bottomInset)
            )
        case .alert:
            return .asymmetric(insertion: .opacity.combined(with: .scale(scale: 1.2)), removal: .opacity)
        case .popover, .card:
            let tip = layer.arrowTip
            return AnyTransition
                .modifier(active: PopoverGrowth(scale: 0.01, tip: tip), identity: PopoverGrowth(scale: 1, tip: tip))
                .combined(with: .opacity)
        }
    }
}

private struct HeadlessWindowSchemeKey: EnvironmentKey {
    static var defaultValue: ColorScheme? { nil }
}

extension EnvironmentValues {
    /// The window's own scheme, which what is presented has where its presenter has it: a layer there as the app opens
    /// is made before the window knows what its page asks for (motu's TwentySix, ios-apps-26 run 53280030438: an alert
    /// over a page asking for dark is dark).
    package var headlessWindowScheme: ColorScheme? {
        get { self[HeadlessWindowSchemeKey.self] }
        set { self[HeadlessWindowSchemeKey.self] = newValue }
    }
}

/// What `preferredColorScheme(_:)` asks for, which is of the nearest presentation, a sheet or the window, as its
/// documentation has it: the window's own background too, black in the dark (motu's recording of LightBulb,
/// run 51821589681, whose whole page is).
private struct PreferredColorSchemeFollower: ViewModifier {
    var isWindow = false

    @State
    private var preferred: ColorScheme?

    @Environment(\.colorScheme)
    private var colorScheme

    func body(content: Content) -> some View {
        content
            .background {
                if isWindow, let preferred, preferred != colorScheme {
                    (preferred == .dark ? Color.black : Color.white).ignoresSafeArea()
                }
            }
            .transformEnvironment(\.colorScheme) { if let preferred { $0 = preferred } }
            .transformEnvironment(\.headlessWindowScheme) { if isWindow { $0 = preferred ?? colorScheme } }
            .onPreferenceChange(PreferredColorSchemeKey.self) { preferred = $0 }
            .transformPreference(PreferredColorSchemeKey.self) { $0 = nil }
    }
}

/// The window with its corners rounded to 10 points once it has receded, for a view at `origin` in it; or what is
/// around that, its four corners.
private struct PresenterPage: Shape {
    var window: CGSize
    var origin: CGPoint
    var isAround = false

    nonisolated func path(in _: CGRect) -> Path {
        let page = CGRect(origin: CGPoint(x: -origin.x, y: -origin.y), size: window)
        let radius = 10 * window.width / (window.width - 32)
        var path = isAround ? Path(page) : Path()
        path.addRoundedRect(in: page, cornerSize: CGSize(width: radius, height: radius), style: .continuous)
        return path
    }
}

private struct PresenterFrameKey: PreferenceKey {
    static var defaultValue: CGRect { .zero }

    static func reduce(value: inout CGRect, nextValue: () -> CGRect) {
        let next = nextValue()
        if next != .zero { value = next }
    }
}

/// A popover scaled about its arrow's tip (in the window, where its layer is drawn).
private struct PopoverGrowth: GeometryEffect {
    var scale: CGFloat
    var tip: CGPoint

    var animatableData: CGFloat {
        get { scale }
        set { scale = newValue }
    }

    nonisolated func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(
            CGAffineTransform(translationX: tip.x, y: tip.y)
                .scaledBy(x: scale, y: scale)
                .translatedBy(x: -tip.x, y: -tip.y)
        )
    }
}

/// A sheet moved down from where it rests.
private struct SheetSlide: GeometryEffect {
    var offset: CGFloat

    var animatableData: CGFloat {
        get { offset }
        set { offset = newValue }
    }

    nonisolated func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 0, y: offset))
    }
}

/// An action sheet moved down from where it rests, by its height and what is under it.
private struct ActionSheetSlide: GeometryEffect {
    var amount: CGFloat
    var below: CGFloat

    var animatableData: CGFloat {
        get { amount }
        set { amount = newValue }
    }

    nonisolated func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 0, y: amount * (size.height + below)))
    }
}

/// The presenter under a page sheet: scaled to leave 16 points on each side of the window, its top at
/// the window's top safe area, as the oracle's is (SheetMotionProbe, capture 50736231446: the
/// presenter's view rests at 16, 62, 370 × 804.43 in a 402 × 874 window with a 62-point top safe
/// area), moved on the sheet's spring. `amount` is 1 receded, 0 at rest; `origin` is where the view is
/// in the window.
package struct PresenterRecede: GeometryEffect {
    package var amount: CGFloat
    package var origin: CGPoint
    package var windowWidth: CGFloat
    package var top: CGFloat

    package init(amount: CGFloat, origin: CGPoint, windowWidth: CGFloat, top: CGFloat) {
        self.amount = amount
        self.origin = origin
        self.windowWidth = windowWidth
        self.top = top
    }

    package var animatableData: CGFloat {
        get { amount }
        set { amount = newValue }
    }

    nonisolated package func effectValue(size: CGSize) -> ProjectionTransform {
        let inset: CGFloat = 16
        guard amount != 0, windowWidth > 2 * inset else { return ProjectionTransform() }
        // A point p of the window goes to (16 + s·p.x, top + s·p.y) receded, and part of the way there
        // as `amount` goes from 0 to 1.
        let scale = 1 - amount * (2 * inset / windowWidth)
        let transform = CGAffineTransform(
            translationX: amount * inset + (scale - 1) * origin.x,
            y: amount * top + (scale - 1) * origin.y
        ).scaledBy(x: scale, y: scale)
        return ProjectionTransform(transform)
    }
}
