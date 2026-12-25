//
//  Sheet.swift
//  OpenSwiftUI
//
//  Status: WIP. A presented sheet is drawn over the window as an iPhone's page sheet, or in a regular
//  width as an iPad's form sheet, and slides in and out as the oracle's does (PresentationLayers.swift);
//  the content's detents say how tall it is (`SheetSettings`).

public import Foundation
public import OpenSwiftUICore

// MARK: - sheet

@available(OpenSwiftUI_v1_0, *)
extension View {
    /// Presents a sheet when a binding to a Boolean value that you provide is true.
    nonisolated public func sheet<Content>(
        isPresented: Binding<Bool>,
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View where Content: View {
        presenting(.sheet, regularKind: .formSheet, isPresented: isPresented, onDismiss: onDismiss) { context in
            AnyView(SheetLayer(content: content(), dismiss: context.dismiss, isForm: context.isRegular))
        }
    }

    /// Presents a sheet using the given item as a data source for the sheet's content.
    nonisolated public func sheet<Item, Content>(
        item: Binding<Item?>,
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping (Item) -> Content
    ) -> some View where Item: Identifiable, Content: View {
        presenting(.sheet, regularKind: .formSheet, isPresented: presentedBinding(item), onDismiss: onDismiss) { context in
            item.wrappedValue.map {
                AnyView(SheetLayer(content: content($0), dismiss: context.dismiss, isForm: context.isRegular))
            }
        }
    }
}

// MARK: - PresentationDetent

/// A type that represents a height where a sheet naturally rests.
@available(OpenSwiftUI_v4_0, *)
public struct PresentationDetent: Hashable, Sendable {
    enum Storage: Hashable, Sendable {
        case medium
        case large
        case fraction(CGFloat)
        case height(CGFloat)
    }

    var storage: Storage

    /// The system detent for a sheet that's approximately half the height of the screen.
    public static let medium = PresentationDetent(storage: .medium)

    /// The system detent for a sheet at full height.
    public static let large = PresentationDetent(storage: .large)

    /// A custom detent with the specified fractional height.
    public static func fraction(_ fraction: CGFloat) -> PresentationDetent {
        PresentationDetent(storage: .fraction(fraction))
    }

    /// A custom detent with the specified height.
    public static func height(_ height: CGFloat) -> PresentationDetent {
        PresentationDetent(storage: .height(height))
    }
}

@available(OpenSwiftUI_v4_0, *)
extension View {
    /// Sets the available detents for the enclosing sheet.
    nonisolated public func presentationDetents(_ detents: Set<PresentationDetent>) -> some View {
        modifier(SheetSetting { $0.detents = detents })
    }

    /// Sets the available detents for the enclosing sheet, giving you programmatic control of the
    /// currently selected detent.
    nonisolated public func presentationDetents(
        _ detents: Set<PresentationDetent>,
        selection: Binding<PresentationDetent>
    ) -> some View {
        modifier(SheetSetting { $0.detents = detents; $0.selection = selection })
    }
}
