//
//  SymbolEffectUnlinked.swift
//  OpenSwiftUI
//
//  Status: API only. Without Apple's Symbols framework (OpenSwiftUISymbolsShims declares its
//  effect types), a symbol effect changes nothing that is drawn: the symbol stays at rest, as a
//  still of one shows it (motu oracle, ApiCases `View.symbolEffect(_:options:value:)`: the star
//  drawn as it is without the effect).

#if !OPENSWIFTUI_LINK_SYMBOLS
@_exported public import OpenSwiftUISymbolsShims
public import OpenSwiftUICore

@available(OpenSwiftUI_v5_0, *)
extension ContentTransition {
    /// Creates a content transition that applies the symbol effect animation to symbol images: the new symbol
    /// takes the old one's place at once.
    public static func symbolEffect<T>(
        _ effect: T,
        options: SymbolEffectOptions = .default
    ) -> ContentTransition where T: ContentTransitionSymbolEffect, T: OpenSwiftUISymbolsShims.SymbolEffect {
        .identity
    }

    /// A content transition that applies the default symbol effect transition to symbol images.
    public static var symbolEffect: ContentTransition { .identity }
}

/// The transition of a symbol coming or going: it is there, or it is not.
@available(OpenSwiftUI_v5_0, *)
public struct SymbolEffectTransition: Transition {
    public init<T>(effect: T, options: SymbolEffectOptions) where T: OpenSwiftUISymbolsShims.SymbolEffect, T: TransitionSymbolEffect {}

    public func body(content: Content, phase: TransitionPhase) -> some View { content }
}

@available(OpenSwiftUI_v5_0, *)
extension Transition where Self == SymbolEffectTransition {
    /// Creates a transition that applies the effect to symbol images within the inserted or removed view.
    public static func symbolEffect<T>(
        _ effect: T,
        options: SymbolEffectOptions = .default
    ) -> SymbolEffectTransition where T: OpenSwiftUISymbolsShims.SymbolEffect, T: TransitionSymbolEffect {
        SymbolEffectTransition(effect: effect, options: options)
    }

    /// A transition that applies the default symbol effect transition to symbol images.
    public static var symbolEffect: SymbolEffectTransition { .symbolEffect(.automatic) }
}

@available(OpenSwiftUI_v5_0, *)
extension AnyTransition {
    /// A transition that applies the default symbol effect transition to symbol images.
    public static var symbolEffect: AnyTransition { AnyTransition(SymbolEffectTransition.symbolEffect) }

    /// Creates a transition that applies the effect to symbol images within the inserted or removed view.
    public static func symbolEffect<T>(
        _ effect: T,
        options: SymbolEffectOptions = .default
    ) -> AnyTransition where T: OpenSwiftUISymbolsShims.SymbolEffect, T: TransitionSymbolEffect {
        AnyTransition(SymbolEffectTransition(effect: effect, options: options))
    }
}

@available(OpenSwiftUI_v5_0, *)
extension View {
    /// Returns a new view with a symbol effect added to it.
    nonisolated public func symbolEffect<T>(
        _ effect: T,
        options: SymbolEffectOptions = .default,
        isActive: Bool = true
    ) -> some View where T: IndefiniteSymbolEffect, T: OpenSwiftUISymbolsShims.SymbolEffect {
        self
    }

    /// Returns a new view with a symbol effect added to it.
    nonisolated public func symbolEffect<T, U>(
        _ effect: T,
        options: SymbolEffectOptions = .default,
        value: U
    ) -> some View where T: DiscreteSymbolEffect, T: OpenSwiftUISymbolsShims.SymbolEffect, U: Equatable {
        self
    }
}
#endif
