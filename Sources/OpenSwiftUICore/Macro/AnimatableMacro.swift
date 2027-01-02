//
//  AnimatableMacro.swift
//  OpenSwiftUICore

/// Gives a type an `animatableData` made of all its variables but those marked `@AnimatableIgnored`.
@attached(member, names: named(animatableData))
@attached(extension, conformances: Animatable)
public macro Animatable() = #externalMacro(
    module: "OpenSwiftUIMacros", type: "AnimatableMacro"
)

/// Leaves a variable out of what `@Animatable` animates.
@attached(peer) public macro AnimatableIgnored() = #externalMacro(
    module: "OpenSwiftUIMacros", type: "AnimatableIgnoredMacro"
)
