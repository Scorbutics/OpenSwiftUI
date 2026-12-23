//
//  CommandMenu.swift
//  OpenSwiftUI
//
//  Written from the public interface and documentation of SwiftUI (MIT).
//  Status: API only. A phone's screen has no menu bar to show the menu in.
//

import OpenAttributeGraphShims
public import OpenSwiftUICore

/// Command menus are stand-alone, top-level containers for controls that perform related, app-specific
/// commands.
@available(OpenSwiftUI_v2_0, *)
@available(tvOS, unavailable)
@available(watchOS, unavailable)
public struct CommandMenu<Content>: Commands where Content: View {
    var name: Text
    var content: Content

    /// Creates a new menu with a localized name for a collection of app-specific commands.
    public init(_ nameKey: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        self.init(Text(nameKey), content: content)
    }

    /// Creates a new menu for a collection of app-specific commands.
    public init(_ name: Text, @ViewBuilder content: () -> Content) {
        self.name = name
        self.content = content()
    }

    /// Creates a new menu for a collection of app-specific commands.
    @_disfavoredOverload
    public init<S>(_ name: S, @ViewBuilder content: () -> Content) where S: StringProtocol {
        self.init(Text(name), content: content)
    }

    public var body: some Commands { EmptyCommands() }
}

@available(*, unavailable)
extension CommandMenu: Sendable {}
