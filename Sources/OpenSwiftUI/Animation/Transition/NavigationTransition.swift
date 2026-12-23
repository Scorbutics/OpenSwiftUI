//
//  NavigationTransition.swift
//  OpenSwiftUI
//
//  Written from the public interface and documentation of SwiftUI (MIT).
//  Status: API only. A navigation destination or a sheet comes in as it does without a transition of its own.
//

public import OpenSwiftUICore

/// A type that defines the transition to use when navigating to a view.
@available(OpenSwiftUI_v6_0, *)
public protocol NavigationTransition {
    func _outputs(for inputs: _NavigationTransitionInputs) -> _NavigationTransitionOutputs
}

@available(OpenSwiftUI_v6_0, *)
public struct _NavigationTransitionInputs: Sendable {}

@available(OpenSwiftUI_v6_0, *)
public struct _NavigationTransitionOutputs: Sendable {}

/// A style that automatically chooses the appropriate presentation transition style for the context.
@available(OpenSwiftUI_v6_0, *)
public struct AutomaticNavigationTransition: NavigationTransition {
    public func _outputs(for inputs: _NavigationTransitionInputs) -> _NavigationTransitionOutputs { .init() }
}

/// A navigation transition that zooms the appearing view from the view matched by its source.
@available(OpenSwiftUI_v6_0, *)
public struct ZoomNavigationTransition: NavigationTransition {
    public func _outputs(for inputs: _NavigationTransitionInputs) -> _NavigationTransitionOutputs { .init() }
}

@available(OpenSwiftUI_v6_0, *)
extension NavigationTransition where Self == AutomaticNavigationTransition {
    public static var automatic: AutomaticNavigationTransition { .init() }
}

@available(OpenSwiftUI_v6_0, *)
extension NavigationTransition where Self == ZoomNavigationTransition {
    /// A navigation transition that zooms the appearing view from a given source view.
    public static func zoom(sourceID: some Hashable, in namespace: Namespace.ID) -> ZoomNavigationTransition { .init() }
}

@available(OpenSwiftUI_v6_0, *)
extension View {
    /// Sets the navigation transition style for this view.
    nonisolated public func navigationTransition(_ style: some NavigationTransition) -> some View { self }
}
