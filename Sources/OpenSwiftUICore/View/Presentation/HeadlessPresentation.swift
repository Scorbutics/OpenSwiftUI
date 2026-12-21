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
    }

    /// Who presents it (each presenting modifier's own id), the same for as long as it is presented.
    package var id: Int
    package var kind: Kind
    /// Changes each time the presenter draws it anew, so its content follows the presenter's state.
    package var version: Int
    package var view: AnyView

    package init(id: Int, kind: Kind, version: Int, view: AnyView) {
        self.id = id
        self.kind = kind
        self.version = version
        self.view = view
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
    package static let sheetTopGap: CGFloat = 10

    package static let alertAnimation = Animation.spring(response: 2 * .pi / (522.35).squareRoot(), dampingFraction: 1)
}

/// What the views under the root present, in the order they are in the hierarchy.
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

/// A headless renderer's root: the app, and over it what it presents.
package struct HeadlessPresentationRoot: View {
    package var content: AnyView
    /// The window's size and top safe area: a receded presenter's top meets the safe area, and a sheet
    /// comes up from the window's bottom.
    package var window: CGSize
    package var topInset: CGFloat

    @State
    private var layers: [PresentedLayer] = []

    /// Where the app's root view is in the window, which the presenter recedes from.
    @State
    private var presenterFrame: CGRect = .zero

    package init(content: AnyView, window: CGSize, topInset: CGFloat) {
        self.content = content
        self.window = window
        self.topInset = topInset
    }

    package var body: some View {
        let isReceded = layers.contains { $0.kind == .sheet }
        ZStack {
            // What is seen around the presenter once it recedes: the window's own black.
            if isReceded {
                Color.black
                    .ignoresSafeArea()
            }
            // Each layer takes every touch in the window and is modal to a screen reader, so the
            // presenter under it is neither touched nor read (PresentationLayers.swift).
            // Receded, its corners are rounded to 10 points (the oracle's presenter layer: corner 10),
            // and it is dimmed by black at 12 % (the dimming view over it: rgba(0, 0, 0, 0.12)).
            content
                .overlay {
                    if isReceded {
                        PresenterCorners(radius: 10 * window.width / (window.width - 32))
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
            if isReceded {
                Color.black.opacity(0.12)
                    .ignoresSafeArea()
                    .transition(.opacity)
            }
            ForEach(layers) { layer in
                layer.view
                    .transition(transition(layer.kind))
                    .zIndex(1)
            }
        }
        .onPreferenceChange(PresenterFrameKey.self) { presenterFrame = $0 }
        .onPreferenceChange(PresentedLayersKey.self) { presented in
            let added = presented.filter { layer in !layers.contains { $0.id == layer.id } }
            let removed = layers.filter { layer in !presented.contains { $0.id == layer.id } }
            let moving = added + removed
            if moving.isEmpty {
                layers = presented
            } else {
                // UIKit animates a presentation whatever transaction presented it.
                let animation = moving.contains { $0.kind == .sheet }
                    ? PresentedLayer.sheetAnimation
                    : PresentedLayer.alertAnimation
                withAnimation(animation) { layers = presented }
            }
        }
        .transformPreference(PresentedLayersKey.self) { $0 = [] }
        .transformPreference(PresenterFrameKey.self) { $0 = .zero }
    }

    private func transition(_ kind: PresentedLayer.Kind) -> AnyTransition {
        switch kind {
        case .sheet:
            // Down by the sheet's own height: its top from the window's bottom edge.
            let height = window.height - (topInset + PresentedLayer.sheetTopGap)
            return .modifier(active: SheetSlide(offset: height), identity: SheetSlide(offset: 0))
        case .alert:
            return .asymmetric(insertion: .opacity.combined(with: .scale(scale: 1.2)), removal: .opacity)
        }
    }
}

/// What is outside a rounded rectangle as large as the view: its four corners.
private struct PresenterCorners: Shape {
    var radius: CGFloat

    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path(rect)
        path.addRoundedRect(in: rect, cornerSize: CGSize(width: radius, height: radius), style: .continuous)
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
