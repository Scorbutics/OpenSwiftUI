//
//  Glass.swift
//  OpenSwiftUI
//
//  Written from the public documentation of SwiftUI for iOS 26 and the oracle's outputs (motu's TwentySix, ios-apps-26 run
//  53251533664, iOS 26.5).
//  Status: WIP: glass is the content under it blurred and lightened, with an edge and a shadow; it does not bend what is
//  behind it, nor do shapes near each other melt together.

public import Foundation
@_spi(Headless) public import OpenSwiftUICore

/// A material that shows what is behind it, as iOS 26's controls and bars are made of.
public struct Glass: Equatable, Sendable {
    enum Kind: Sendable { case regular, clear, identity }

    var kind: Kind
    var tint: Color?
    var isInteractive = false

    /// The glass of bars and buttons.
    public static var regular: Glass { Glass(kind: .regular) }

    /// Glass that shows more of what is behind it.
    public static var clear: Glass { Glass(kind: .clear) }

    /// No glass: the content as it is.
    public static var identity: Glass { Glass(kind: .identity) }

    /// The glass with a colour in it.
    public func tint(_ color: Color?) -> Glass {
        var glass = self
        glass.tint = color
        return glass
    }

    /// Whether the glass answers a touch.
    public func interactive(_ isEnabled: Bool = true) -> Glass {
        var glass = self
        glass.isInteractive = isEnabled
        return glass
    }
}

/// The shape glass has where none is asked for: a capsule.
public struct DefaultGlassEffectShape: Shape {
    public init() {}

    nonisolated public func path(in rect: CGRect) -> Path { Capsule(style: .continuous).path(in: rect) }
}

#if !canImport(Darwin)
/// What glass looks like in a shape (TwentySix: white over white with a soft shadow about it, 251 over 242, and, over
/// yellow (255, 240, 178), (255, 251, 208)).
struct GlassFill<S: Shape>: View {
    var glass: Glass = .regular
    var shape: S

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if glass.kind != .identity {
            let isDark = colorScheme == .dark
            ZStack {
                BackdropView(effect: BackdropEffect(color: .clear, filters: [.blur(BlurStyle(radius: glass.kind == .clear ? 4 : 12, isOpaque: true)), .saturation(1.3)]))
                isDark ? Color(white: 0.16, opacity: glass.kind == .clear ? 0.2 : 0.62) : Color(white: 1, opacity: glass.kind == .clear ? 0.25 : 0.68)
                if let tint = glass.tint { tint }
            }
            .clipShape(shape)
            .overlay { shape.stroke(Color(white: 1, opacity: isDark ? 0.18 : 0.6), lineWidth: 1.0 / 3) }
            .background { GlassShadow(shape: shape) }
            .accessibilityHidden(true)
        }
    }
}

/// What glass throws around it, and not under it, where it would be seen through (TwentySix's menu, run 53256070733: over
/// white 249 at its top edge, 246 at its sides, 240 under it, gone 35 points from it).
struct GlassShadow<S: Shape>: View {
    var shape: S

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        shape.fill(Color.black)
            .shadow(color: .black.opacity(colorScheme == .dark ? 0.3 : 0.1), radius: 16, x: 0, y: 6)
            .clipShape(Around(shape: shape), style: FillStyle(eoFill: true))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private struct Around: Shape {
        var shape: S

        nonisolated func path(in rect: CGRect) -> Path {
            var path = shape.path(in: rect)
            path.addRect(rect.insetBy(dx: -60, dy: -60))
            return path
        }
    }
}

/// The thicker glass of what is presented: under it all is blurred and made light, its colours kept.
struct GlassPane<S: Shape>: View {
    enum Kind {
        /// An alert's and a dialog's (TwentySix, run 53256070733: 255 230 104 over a dimmed yellow of 204 163 0, 245 over white).
        case alert
        /// A menu's: 250 over white.
        case menu
        /// A sheet's that is not full height: 248 224 129 over the same yellow.
        case sheet
    }

    var kind: Kind
    var shape: S
    var hasShadow = true

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isDark = colorScheme == .dark
        // (In the dark, the same pages asked for dark, ios-apps-26 run 53280030438: 23 over a dimmed 15, 15 over black.)
        let curve: GraphicsFilter.Curve = switch (kind, isDark) {
        case (.alert, false): .init((0.48, 0.74, 1, 0.965))
        case (.menu, false): .init((0.48, 0.74, 1, 0.98))
        case (.sheet, false): .init((0.45, 0.7, 1, 0.98))
        case (_, true): .init((0.06, 0.11, 0.2, 0.35))
        }
        BackdropView(effect: BackdropEffect(color: .clear, filters: [
            .blur(BlurStyle(radius: 20, isOpaque: true)), .luminanceCurve(.init(curve: curve, amount: 1)), .saturation(kind == .sheet ? 0.58 : 0.77),
        ]))
        .clipShape(shape)
        .overlay { shape.stroke(Color(white: 1, opacity: isDark ? 0.18 : 0.6), lineWidth: 1.0 / 3) }
        .background { if hasShadow { GlassShadow(shape: shape) } }
        .accessibilityHidden(true)
    }
}
#endif

extension View {
    /// Puts glass behind the view, in the shape given.
    nonisolated public func glassEffect(_ glass: Glass = .regular, in shape: some Shape = DefaultGlassEffectShape()) -> some View {
        #if canImport(Darwin)
        background(shape.fill(.regularMaterial))
        #else
        background { GlassFill(glass: glass, shape: shape) }
        #endif
    }

    /// Says which glass the view's is, as it comes and goes.
    nonisolated public func glassEffectID(_ id: (some Hashable & Sendable)?, in namespace: Namespace.ID) -> some View { self }

    /// Says whose glass the view's is one with.
    nonisolated public func glassEffectUnion(id: (some Hashable & Sendable)?, namespace: Namespace.ID) -> some View { self }

    /// How the view's glass comes and goes.
    nonisolated public func glassEffectTransition(_ transition: GlassEffectTransition) -> some View { self }
}

/// How glass comes and goes.
public struct GlassEffectTransition: Sendable {
    enum Kind: Sendable { case identity, matchedGeometry, materialize }

    var kind: Kind

    /// At once.
    public static var identity: GlassEffectTransition { .init(kind: .identity) }
    /// Out of the glass beside it, and into it.
    public static var matchedGeometry: GlassEffectTransition { .init(kind: .matchedGeometry) }
    /// Fading in its place.
    public static var materialize: GlassEffectTransition { .init(kind: .materialize) }
}

/// Holds several views of glass, whose shapes it draws together.
public struct GlassEffectContainer<Content>: View where Content: View {
    var content: Content

    public init(spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) { self.content = content() }

    public var body: some View { content }
}

@available(*, unavailable)
extension GlassEffectContainer: Sendable {}
