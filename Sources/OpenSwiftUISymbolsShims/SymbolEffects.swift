//
//  SymbolEffects.swift
//  OpenSwiftUISymbolsShims
//
//  Status: API only. Where Apple's Symbols framework is not linked, the symbol effect types its
//  public documentation declares (the protocols, the options, the common effects), so that code
//  naming them builds. Nothing animates a symbol here: an effect leaves it drawn at rest.

// MARK: - Protocols

/// An effect applied to a symbol image.
public protocol SymbolEffect: Sendable {}

/// A symbol effect that plays once each time a value changes.
public protocol DiscreteSymbolEffect: SymbolEffect {}

/// A symbol effect that applies while it is active.
public protocol IndefiniteSymbolEffect: SymbolEffect {}

/// A symbol effect that animates a symbol's insertion or removal.
public protocol TransitionSymbolEffect: SymbolEffect {}

/// A symbol effect that animates a change of one symbol to another.
public protocol ContentTransitionSymbolEffect: SymbolEffect {}

// MARK: - SymbolEffectOptions

/// Options that configure how effects apply to symbol-based images.
public struct SymbolEffectOptions: Equatable, Sendable {
    var speed: Double = 1
    var repeatCount: Int?? = .none

    /// The default options.
    public static var `default`: SymbolEffectOptions { SymbolEffectOptions() }

    /// Options that repeat the effect indefinitely.
    public static var repeating: SymbolEffectOptions { SymbolEffectOptions().repeating }

    /// Options that play the effect once.
    public static var nonRepeating: SymbolEffectOptions { SymbolEffectOptions().nonRepeating }

    /// Options that play the effect at a speed multiplier.
    public static func speed(_ speed: Double) -> SymbolEffectOptions { SymbolEffectOptions().speed(speed) }

    /// Options that repeat the effect a number of times (nil: indefinitely).
    public static func `repeat`(_ count: Int?) -> SymbolEffectOptions { SymbolEffectOptions().repeat(count) }

    public var repeating: SymbolEffectOptions { `repeat`(nil) }

    public var nonRepeating: SymbolEffectOptions { `repeat`(1) }

    public func speed(_ speed: Double) -> SymbolEffectOptions {
        var options = self
        options.speed = speed
        return options
    }

    public func `repeat`(_ count: Int?) -> SymbolEffectOptions {
        var options = self
        options.repeatCount = .some(count)
        return options
    }
}

// MARK: - Effects

/// Whether an effect applies to a symbol's layers in turn or to the whole symbol at once, and the
/// direction it moves in: what the effects below record (nothing draws them here).
public struct _SymbolEffectVariant: Equatable, Sendable {
    var byLayer = false
    var direction = 0
}

/// A symbol effect that applies the Bounce animation.
public struct BounceSymbolEffect: DiscreteSymbolEffect, IndefiniteSymbolEffect, Equatable {
    var variant = _SymbolEffectVariant()
    public var up: BounceSymbolEffect { var e = self; e.variant.direction = 1; return e }
    public var down: BounceSymbolEffect { var e = self; e.variant.direction = -1; return e }
    public var byLayer: BounceSymbolEffect { var e = self; e.variant.byLayer = true; return e }
    public var wholeSymbol: BounceSymbolEffect { var e = self; e.variant.byLayer = false; return e }
}

extension SymbolEffect where Self == BounceSymbolEffect {
    public static var bounce: BounceSymbolEffect { BounceSymbolEffect() }
}

/// A symbol effect that applies the Pulse animation.
public struct PulseSymbolEffect: DiscreteSymbolEffect, IndefiniteSymbolEffect, Equatable {
    var variant = _SymbolEffectVariant()
    public var byLayer: PulseSymbolEffect { var e = self; e.variant.byLayer = true; return e }
    public var wholeSymbol: PulseSymbolEffect { var e = self; e.variant.byLayer = false; return e }
}

extension SymbolEffect where Self == PulseSymbolEffect {
    public static var pulse: PulseSymbolEffect { PulseSymbolEffect() }
}

/// A symbol effect that replaces the opacity of variable layers.
public struct VariableColorSymbolEffect: DiscreteSymbolEffect, IndefiniteSymbolEffect, Equatable {
    var isIterative = false
    var isReversing = false
    var hidesInactiveLayers = false
    public var iterative: VariableColorSymbolEffect { var e = self; e.isIterative = true; return e }
    public var cumulative: VariableColorSymbolEffect { var e = self; e.isIterative = false; return e }
    public var reversing: VariableColorSymbolEffect { var e = self; e.isReversing = true; return e }
    public var nonReversing: VariableColorSymbolEffect { var e = self; e.isReversing = false; return e }
    public var hideInactiveLayers: VariableColorSymbolEffect { var e = self; e.hidesInactiveLayers = true; return e }
    public var dimInactiveLayers: VariableColorSymbolEffect { var e = self; e.hidesInactiveLayers = false; return e }
}

extension SymbolEffect where Self == VariableColorSymbolEffect {
    public static var variableColor: VariableColorSymbolEffect { VariableColorSymbolEffect() }
}

/// A symbol effect that scales symbol-based images.
public struct ScaleSymbolEffect: IndefiniteSymbolEffect, TransitionSymbolEffect, Equatable {
    var variant = _SymbolEffectVariant()
    public var up: ScaleSymbolEffect { var e = self; e.variant.direction = 1; return e }
    public var down: ScaleSymbolEffect { var e = self; e.variant.direction = -1; return e }
    public var byLayer: ScaleSymbolEffect { var e = self; e.variant.byLayer = true; return e }
    public var wholeSymbol: ScaleSymbolEffect { var e = self; e.variant.byLayer = false; return e }
}

extension SymbolEffect where Self == ScaleSymbolEffect {
    public static var scale: ScaleSymbolEffect { ScaleSymbolEffect() }
}

/// A symbol effect that animates a symbol in.
public struct AppearSymbolEffect: IndefiniteSymbolEffect, TransitionSymbolEffect, Equatable {
    var variant = _SymbolEffectVariant()
    public var up: AppearSymbolEffect { var e = self; e.variant.direction = 1; return e }
    public var down: AppearSymbolEffect { var e = self; e.variant.direction = -1; return e }
    public var byLayer: AppearSymbolEffect { var e = self; e.variant.byLayer = true; return e }
    public var wholeSymbol: AppearSymbolEffect { var e = self; e.variant.byLayer = false; return e }
}

extension SymbolEffect where Self == AppearSymbolEffect {
    public static var appear: AppearSymbolEffect { AppearSymbolEffect() }
}

/// A symbol effect that animates a symbol out.
public struct DisappearSymbolEffect: IndefiniteSymbolEffect, TransitionSymbolEffect, Equatable {
    var variant = _SymbolEffectVariant()
    public var up: DisappearSymbolEffect { var e = self; e.variant.direction = 1; return e }
    public var down: DisappearSymbolEffect { var e = self; e.variant.direction = -1; return e }
    public var byLayer: DisappearSymbolEffect { var e = self; e.variant.byLayer = true; return e }
    public var wholeSymbol: DisappearSymbolEffect { var e = self; e.variant.byLayer = false; return e }
}

extension SymbolEffect where Self == DisappearSymbolEffect {
    public static var disappear: DisappearSymbolEffect { DisappearSymbolEffect() }
}

/// A symbol effect that wiggles a symbol.
public struct WiggleSymbolEffect: DiscreteSymbolEffect, IndefiniteSymbolEffect, Equatable {
    var variant = _SymbolEffectVariant()
    public var byLayer: WiggleSymbolEffect { var e = self; e.variant.byLayer = true; return e }
    public var wholeSymbol: WiggleSymbolEffect { var e = self; e.variant.byLayer = false; return e }
}

extension SymbolEffect where Self == WiggleSymbolEffect {
    public static var wiggle: WiggleSymbolEffect { WiggleSymbolEffect() }
}

/// A symbol effect that makes a symbol breathe.
public struct BreatheSymbolEffect: DiscreteSymbolEffect, IndefiniteSymbolEffect, Equatable {
    var variant = _SymbolEffectVariant()
    public var byLayer: BreatheSymbolEffect { var e = self; e.variant.byLayer = true; return e }
    public var wholeSymbol: BreatheSymbolEffect { var e = self; e.variant.byLayer = false; return e }
}

extension SymbolEffect where Self == BreatheSymbolEffect {
    public static var breathe: BreatheSymbolEffect { BreatheSymbolEffect() }
}

/// A symbol effect that rotates a symbol.
public struct RotateSymbolEffect: DiscreteSymbolEffect, IndefiniteSymbolEffect, Equatable {
    var variant = _SymbolEffectVariant()
    public var byLayer: RotateSymbolEffect { var e = self; e.variant.byLayer = true; return e }
    public var wholeSymbol: RotateSymbolEffect { var e = self; e.variant.byLayer = false; return e }
    public var clockwise: RotateSymbolEffect { var e = self; e.variant.direction = 1; return e }
    public var counterClockwise: RotateSymbolEffect { var e = self; e.variant.direction = -1; return e }
}

extension SymbolEffect where Self == RotateSymbolEffect {
    public static var rotate: RotateSymbolEffect { RotateSymbolEffect() }
}

/// A symbol effect that replaces one symbol with another.
public struct ReplaceSymbolEffect: ContentTransitionSymbolEffect, Equatable {
    var variant = _SymbolEffectVariant()
    public var downUp: ReplaceSymbolEffect { var e = self; e.variant.direction = -1; return e }
    public var upUp: ReplaceSymbolEffect { var e = self; e.variant.direction = 1; return e }
    public var offUp: ReplaceSymbolEffect { var e = self; e.variant.direction = 1; return e }
    public var byLayer: ReplaceSymbolEffect { var e = self; e.variant.byLayer = true; return e }
    public var wholeSymbol: ReplaceSymbolEffect { var e = self; e.variant.byLayer = false; return e }

    /// Replaces the parts two related symbols do not share, or as `fallback` does when they are not related.
    public func magic(fallback: ReplaceSymbolEffect) -> MagicReplace { MagicReplace(fallback: fallback) }

    public struct MagicReplace: ContentTransitionSymbolEffect, Equatable {
        var fallback: ReplaceSymbolEffect
    }
}

extension SymbolEffect where Self == ReplaceSymbolEffect {
    public static var replace: ReplaceSymbolEffect { ReplaceSymbolEffect() }
}

/// A transition that applies the default animation to a symbol, in a context-sensitive manner.
public struct AutomaticSymbolEffect: TransitionSymbolEffect, ContentTransitionSymbolEffect, Equatable {}

extension SymbolEffect where Self == AutomaticSymbolEffect {
    public static var automatic: AutomaticSymbolEffect { AutomaticSymbolEffect() }
}

/// A symbol effect that draws a symbol stroke after stroke (iOS 26).
public struct DrawOnSymbolEffect: IndefiniteSymbolEffect, TransitionSymbolEffect, Equatable {
    var variant = _SymbolEffectVariant()
    public var byLayer: DrawOnSymbolEffect { var e = self; e.variant.byLayer = true; return e }
    public var wholeSymbol: DrawOnSymbolEffect { var e = self; e.variant.byLayer = false; return e }
    public var individually: DrawOnSymbolEffect { var e = self; e.variant.byLayer = true; return e }
}

extension SymbolEffect where Self == DrawOnSymbolEffect {
    public static var drawOn: DrawOnSymbolEffect { DrawOnSymbolEffect() }
}

/// A symbol effect that takes a symbol away stroke after stroke (iOS 26).
public struct DrawOffSymbolEffect: IndefiniteSymbolEffect, TransitionSymbolEffect, Equatable {
    var variant = _SymbolEffectVariant()
    public var byLayer: DrawOffSymbolEffect { var e = self; e.variant.byLayer = true; return e }
    public var wholeSymbol: DrawOffSymbolEffect { var e = self; e.variant.byLayer = false; return e }
    public var individually: DrawOffSymbolEffect { var e = self; e.variant.byLayer = true; return e }
    public var reversed: DrawOffSymbolEffect { var e = self; e.variant.direction = -1; return e }
    public var nonReversed: DrawOffSymbolEffect { var e = self; e.variant.direction = 0; return e }
}

extension SymbolEffect where Self == DrawOffSymbolEffect {
    public static var drawOff: DrawOffSymbolEffect { DrawOffSymbolEffect() }
}
