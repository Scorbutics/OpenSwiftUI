//
//  GlassButtonStyle.swift
//  OpenSwiftUI
//
//  Written from the public documentation of SwiftUI for iOS 26 and the oracle's outputs (motu's TwentySix, ios-apps-26 run
//  53251533664, iOS 26.5).
//  Status: WIP: its room is a bordered button's.

public import OpenSwiftUICore

extension PrimitiveButtonStyle where Self == GlassButtonStyle {
    /// A button of glass.
    @MainActor @preconcurrency public static var glass: GlassButtonStyle { .init() }

    /// A button of the glass given.
    @MainActor @preconcurrency public static func glass(_ glass: Glass) -> GlassButtonStyle { .init(glass) }
}

extension PrimitiveButtonStyle where Self == GlassProminentButtonStyle {
    /// A button of glass in the tint's colour.
    @MainActor @preconcurrency public static var glassProminent: GlassProminentButtonStyle { .init() }
}

/// A button style that puts glass behind the button's label.
public struct GlassButtonStyle: PrimitiveButtonStyle {
    var glass: Glass = .regular

    nonisolated public init() {}

    nonisolated public init(_ glass: Glass) { self.glass = glass }

    public func makeBody(configuration: Configuration) -> some View {
        #if canImport(Darwin)
        Button(configuration).buttonStyle(.bordered)
        #else
        Button(configuration)
            .buttonStyle(GlassButtonLook(glass: glass))
            .input(ButtonContainerIsBorderedInput.self)
        #endif
    }
}

@available(*, unavailable)
extension GlassButtonStyle: Sendable {}

/// A button style that puts glass in the tint's colour behind the button's label.
public struct GlassProminentButtonStyle: PrimitiveButtonStyle {
    nonisolated public init() {}

    public func makeBody(configuration: Configuration) -> some View { BorderedProminentButtonStyle().makeBody(configuration: configuration) }
}

@available(*, unavailable)
extension GlassProminentButtonStyle: Sendable {}

#if !canImport(Darwin)
private struct GlassButtonLook: ButtonStyle {
    var glass: Glass

    private let spec = BorderedButtonSpec()

    init(glass: Glass) { self.glass = glass }

    @Environment(\.buttonBorderShape) private var shape
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        HStack { configuration.label }
            .environment(\.defaultFont, spec.defaultFont)
            .multilineTextAlignment(.center)
            .buttonDefaultRenderingMode()
            .defaultForegroundStyle(configuration.role == .destructive ? AnyShapeStyle(Color.red) : isEnabled ? AnyShapeStyle(.primary) : AnyShapeStyle(.tertiary))
            .padding(shape == .circle ? EdgeInsets(top: spec.padding.top, leading: spec.padding.top, bottom: spec.padding.bottom, trailing: spec.padding.bottom) : spec.padding)
            .background { GlassFill(glass: glass, shape: ResolvedBorderShape(controlSize: spec.controlSize, base: shape == .automatic ? .capsule : shape, padding: .zero)) }
            .opacity(configuration.isPressed ? 0.75 : 1)
            .contentShape(Capsule())
    }
}
#endif
