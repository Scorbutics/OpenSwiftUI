//
//  DismissAction.swift
//  OpenSwiftUI
//
//  Status: WIP. The environment's dismiss action and isPresented, as SwiftUI documents them. A
//  presentation sets them for its content; this engine presents nothing yet (Sheet.swift), so a view
//  is never presented: `isPresented` is false and dismissing it has no effect, as SwiftUI documents
//  for a view that is not presented. New code, MIT.

public import OpenSwiftUICore

/// An action that dismisses a presentation.
///
/// Use the ``EnvironmentValues/dismiss`` environment value to get the instance of this structure for
/// a given ``Environment``. Then call the instance to perform the dismissal. You call the instance
/// directly because it defines a ``DismissAction/callAsFunction()`` method that Swift calls when you
/// call the instance.
@available(OpenSwiftUI_v3_0, *)
public struct DismissAction: Sendable {
    let action: @MainActor @Sendable () -> Void

    init(action: @escaping @MainActor @Sendable () -> Void = {}) {
        self.action = action
    }

    /// Dismisses the view if it is currently presented. If the view is not presented, it has no effect.
    @MainActor @preconcurrency
    public func callAsFunction() {
        action()
    }
}

private struct DismissActionKey: EnvironmentKey {
    static var defaultValue: DismissAction { DismissAction() }
}

private struct IsPresentedKey: EnvironmentKey {
    static var defaultValue: Bool { false }
}

@available(OpenSwiftUI_v3_0, *)
extension EnvironmentValues {
    /// An action that dismisses the current presentation.
    public var dismiss: DismissAction {
        get { self[DismissActionKey.self] }
        set { self[DismissActionKey.self] = newValue }
    }

    /// A Boolean value that indicates whether the view associated with this environment is currently
    /// presented.
    public var isPresented: Bool {
        get { self[IsPresentedKey.self] }
        set { self[IsPresentedKey.self] = newValue }
    }
}
