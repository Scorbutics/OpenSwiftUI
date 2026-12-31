//
//  HeaderProminence.swift
//  OpenSwiftUI
//
//  Written from the public interface and documentation of SwiftUI (MIT).

public import OpenSwiftUICore

/// A type indicating the prominence of a view hierarchy.
@available(OpenSwiftUI_v3_0, *)
public enum Prominence: Sendable, Hashable {
    /// The standard prominence.
    case standard

    /// An increased prominence.
    case increased
}

private struct HeaderProminenceKey: EnvironmentKey {
    static var defaultValue: Prominence { .standard }
}

/// As the environment has it, on each view of the section: a list draws the header itself. Without one, it is the list's.
struct ListHeaderProminenceTraitKey: _ViewTraitKey {
    static var defaultValue: Prominence? { nil }
}

@available(OpenSwiftUI_v3_0, *)
extension EnvironmentValues {
    /// The prominence to apply to section headers within a view.
    public var headerProminence: Prominence {
        get { self[HeaderProminenceKey.self] }
        set { self[HeaderProminenceKey.self] = newValue }
    }
}

@available(OpenSwiftUI_v3_0, *)
extension View {
    /// Sets the header prominence for this view.
    nonisolated public func headerProminence(_ prominence: Prominence) -> some View {
        environment(\.headerProminence, prominence)
            ._trait(ListHeaderProminenceTraitKey.self, prominence)
    }
}
