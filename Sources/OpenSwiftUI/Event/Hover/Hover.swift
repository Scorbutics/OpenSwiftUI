//
//  Hover.swift
//  OpenSwiftUI
//
//  Written from the public interface and documentation of SwiftUI (MIT).
//  Status: the hover actions and effects are declared and recorded. The Linux hosts have no pointer
//  yet, as an iPhone without one: an action is never called and an effect never shown, so a view
//  draws as it is (as the oracle draws it).
//

public import Foundation
public import OpenSwiftUICore

/// An effect applied when the pointer hovers over a view.
@available(OpenSwiftUI_v2_0, *)
public struct HoverEffect: Sendable {
    enum Kind: Sendable { case automatic, highlight, lift }

    let kind: Kind

    /// An effect that attempts to determine the effect automatically.
    public static let automatic = HoverEffect(kind: .automatic)

    /// An effect that morphs the pointer into a platter behind the view and shows a light source
    /// indicating position.
    public static let highlight = HoverEffect(kind: .highlight)

    /// An effect that slides the pointer under the view and disappears as the view scales up and
    /// gains a shadow.
    public static let lift = HoverEffect(kind: .lift)
}

struct HoverConfiguration {
    var effect: HoverEffect?
    var isEffectDisabled = false
}

private struct HoverConfigurationKey: EnvironmentKey {
    static var defaultValue: HoverConfiguration { .init() }
}

private struct IsHoverEffectEnabledKey: EnvironmentKey {
    static var defaultValue: Bool { true }
}

extension EnvironmentValues {
    var hoverConfiguration: HoverConfiguration {
        get { self[HoverConfigurationKey.self] }
        set { self[HoverConfigurationKey.self] = newValue }
    }
}

@available(OpenSwiftUI_v5_0, *)
extension EnvironmentValues {
    /// A Boolean value that indicates whether the view associated with this environment allows
    /// hover effects to be displayed.
    public var isHoverEffectEnabled: Bool {
        get { self[IsHoverEffectEnabledKey.self] }
        set { self[IsHoverEffectEnabledKey.self] = newValue }
    }
}

/// The handlers of a view the pointer may enter.
struct HoverActionModifier: ViewModifier {
    var action: (Bool) -> Void

    func body(content: Content) -> some View {
        content
    }
}

@available(OpenSwiftUI_v2_0, *)
extension View {
    /// Adds an action to perform when the user moves the pointer over or away from the view's frame.
    nonisolated public func onHover(perform action: @escaping (Bool) -> Void) -> some View {
        modifier(HoverActionModifier(action: action))
    }

    /// Applies a hover effect to this view.
    nonisolated public func hoverEffect(_ effect: HoverEffect = .automatic) -> some View {
        transformEnvironment(\.hoverConfiguration) { $0.effect = effect }
    }
}

@available(OpenSwiftUI_v5_0, *)
extension View {
    /// Applies a hover effect to this view, optionally adding it to a hover effect group.
    nonisolated public func hoverEffect(_ effect: HoverEffect = .automatic, isEnabled: Bool = true) -> some View {
        transformEnvironment(\.hoverConfiguration) { $0.effect = isEnabled ? effect : nil }
    }

    /// Adds a condition that controls whether this view can display hover effects.
    nonisolated public func hoverEffectDisabled(_ disabled: Bool = true) -> some View {
        transformEnvironment(\.isHoverEffectEnabled) { $0 = $0 && !disabled }
    }
}
