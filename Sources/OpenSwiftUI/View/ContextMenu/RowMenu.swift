//
//  RowMenu.swift
//  OpenSwiftUI
//
//  Status: OpenSwiftUI addition for platforms without UIKit's lists. What `contextMenu(forSelectionType:menu:primaryAction:)`
//  gives the rows of the lists in it: the menu of what a row is selected by, and what a touch on it does.

#if !canImport(Darwin)
import OpenSwiftUICore

struct RowMenu {
    /// None for a row that is not selected by the menu's type.
    var menu: (Subview) -> ContextMenuContent?
    var action: ((Subview) -> Void)?
}

struct RowMenuModifier<Item, MenuContent>: ViewModifier where Item: Hashable, MenuContent: View {
    var menu: (Set<Item>) -> MenuContent
    var action: ((Set<Item>) -> Void)?

    func body(content: Content) -> some View {
        content.environment(\.rowMenu, RowMenu(
            menu: { row in
                row.base.traits.tag(for: Item.self).map { ContextMenuContent(menu: AnyView(menu([$0])), preview: nil) }
            },
            action: action.map { action in { row in if let item = row.base.traits.tag(for: Item.self) { action([item]) } } }
        ))
    }
}

private struct RowMenuKey: EnvironmentKey {
    static var defaultValue: RowMenu? { nil }
}

extension EnvironmentValues {
    var rowMenu: RowMenu? {
        get { self[RowMenuKey.self] }
        set { self[RowMenuKey.self] = newValue }
    }
}
#endif
