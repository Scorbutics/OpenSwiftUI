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
