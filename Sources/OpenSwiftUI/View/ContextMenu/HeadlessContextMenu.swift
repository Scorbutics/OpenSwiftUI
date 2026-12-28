//
//  HeadlessContextMenu.swift
//  OpenSwiftUI
//
//  Status: OpenSwiftUI addition for platforms without UIKit's context menus. A view held for half a second is left
//  sharp while the window around it is blurred, and its menu opens beside it; where it has a preview, that is shown in its
//  place. In a list's row the menu is the whole row's. Measured on iOS with motu's Presses.

#if !canImport(Darwin)
import Foundation
@_spi(ForOpenSwiftUIOnly)
import OpenSwiftUICore

/// What a view's context menu shows.
final class ContextMenuContent {
    var menu: AnyView
    var preview: AnyView?

    init(menu: AnyView, preview: AnyView?) {
        self.menu = menu
        self.preview = preview
    }
}

struct HeadlessContextMenu: ViewModifier {
    /// None: the view has no menu, for now.
    var content: ContextMenuContent?

    @Environment(\.isInListRow) private var isInListRow
    @State private var isPresented = false
    @State private var lift = ContextMenuLift()

    /// The corners of what is held, which is not asked: a card's, most often.
    private static var cornerRadius: CGFloat { 12 }

    static var press: LongPressGesture { LongPressGesture(minimumDuration: 0.5) }

    func body(content view: Content) -> some View {
        view
            .scaleEffect(isPresented ? lift.scale : 1)
            .offset(isPresented ? lift.offset : .zero)
            .zIndex(isPresented ? 1 : 0)
            // Its row's, in a list: only what is not in one has it itself.
            .transformPreference(ListRowLinkKey.self) { [isInListRow, content] in
                if isInListRow { $0.menu = content }
            }
            .highPriorityGesture(Self.press.onEnded { _ in isPresented = true }, including: isInListRow || content == nil ? .subviews : .all)
            .modifier(OpensContextMenu(isPresented: $isPresented, content: content, cornerRadius: Self.cornerRadius, lift: $lift))
    }
}

/// Presents a context menu over the window, around the view it is on.
struct OpensContextMenu: ViewModifier {
    @Binding var isPresented: Bool
    var content: ContextMenuContent?
    var cornerRadius: CGFloat
    /// Where the view goes while its menu is open; none: it stays.
    var lift: Binding<ContextMenuLift>?

    func body(content view: Content) -> some View {
        view.presenting(.contextMenu, regularKind: .contextMenu, isPresented: $isPresented) { [content, cornerRadius, lift] context in
            content.map { AnyView(ContextMenuLayer(content: $0, anchor: context.anchor, cornerRadius: cornerRadius, lift: lift, dismiss: context.dismiss)) }
        }
    }
}
#endif
