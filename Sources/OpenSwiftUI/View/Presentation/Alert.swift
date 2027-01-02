//
//  Alert.swift
//  OpenSwiftUI
//
//  Written from the public interface and documentation of SwiftUI (MIT).
//  Status: WIP. A presented alert is drawn over the window as an iPhone's alert, and fades in and
//  out as the oracle's does (PresentationLayers.swift). A full-screen cover is drawn over the
//  window; a popover, in a regular width, under its source, and in a compact one as a page sheet; a
//  confirmation dialog, in a regular width, as a popover, and in a compact one as an action sheet. The
//  presentation modifiers that configure them compile and change nothing.
//

public import Foundation
@_spi(Headless) public import OpenSwiftUICore

// MARK: - alert

@available(OpenSwiftUI_v3_0, *)
extension View {
    /// Presents an alert when a given condition is true, using a localized string key for the title.
    nonisolated public func alert<A>(
        _ titleKey: LocalizedStringKey,
        isPresented: Binding<Bool>,
        @ViewBuilder actions: () -> A
    ) -> some View where A: View {
        let actions = AnyView(actions())
        let message: AnyView? = nil
        let title = Text(titleKey)
        return presenting(.alert, isPresented: isPresented) { dismiss in
            AnyView(AlertLayer(title: title, message: message, actions: actions, dismiss: dismiss))
        }
    }

    /// Presents an alert when a given condition is true, using a string variable as a title.
    @_disfavoredOverload
    nonisolated public func alert<S, A>(
        _ title: S,
        isPresented: Binding<Bool>,
        @ViewBuilder actions: () -> A
    ) -> some View where S: StringProtocol, A: View {
        let actions = AnyView(actions())
        let message: AnyView? = nil
        let title = Text(title)
        return presenting(.alert, isPresented: isPresented) { dismiss in
            AnyView(AlertLayer(title: title, message: message, actions: actions, dismiss: dismiss))
        }
    }

    /// Presents an alert when a given condition is true, using a text view for the title.
    nonisolated public func alert<A>(
        _ title: Text,
        isPresented: Binding<Bool>,
        @ViewBuilder actions: () -> A
    ) -> some View where A: View {
        let actions = AnyView(actions())
        let message: AnyView? = nil
        let title = title
        return presenting(.alert, isPresented: isPresented) { dismiss in
            AnyView(AlertLayer(title: title, message: message, actions: actions, dismiss: dismiss))
        }
    }

    /// Presents an alert with a message when a given condition is true, using a localized string
    /// key for a title.
    nonisolated public func alert<A, M>(
        _ titleKey: LocalizedStringKey,
        isPresented: Binding<Bool>,
        @ViewBuilder actions: () -> A,
        @ViewBuilder message: () -> M
    ) -> some View where A: View, M: View {
        let actions = AnyView(actions())
        let message: AnyView? = AnyView(message())
        let title = Text(titleKey)
        return presenting(.alert, isPresented: isPresented) { dismiss in
            AnyView(AlertLayer(title: title, message: message, actions: actions, dismiss: dismiss))
        }
    }

    /// Presents an alert with a message when a given condition is true using a string variable as
    /// a title.
    @_disfavoredOverload
    nonisolated public func alert<S, A, M>(
        _ title: S,
        isPresented: Binding<Bool>,
        @ViewBuilder actions: () -> A,
        @ViewBuilder message: () -> M
    ) -> some View where S: StringProtocol, A: View, M: View {
        let actions = AnyView(actions())
        let message: AnyView? = AnyView(message())
        let title = Text(title)
        return presenting(.alert, isPresented: isPresented) { dismiss in
            AnyView(AlertLayer(title: title, message: message, actions: actions, dismiss: dismiss))
        }
    }

    /// Presents an alert with a message when a given condition is true using a text view as a title.
    nonisolated public func alert<A, M>(
        _ title: Text,
        isPresented: Binding<Bool>,
        @ViewBuilder actions: () -> A,
        @ViewBuilder message: () -> M
    ) -> some View where A: View, M: View {
        let actions = AnyView(actions())
        let message: AnyView? = AnyView(message())
        let title = title
        return presenting(.alert, isPresented: isPresented) { dismiss in
            AnyView(AlertLayer(title: title, message: message, actions: actions, dismiss: dismiss))
        }
    }

    /// Presents an alert using the given data to produce the alert's content and a localized string
    /// key for a title.
    nonisolated public func alert<A, T>(
        _ titleKey: LocalizedStringKey,
        isPresented: Binding<Bool>,
        presenting data: T?,
        @ViewBuilder actions: (T) -> A
    ) -> some View where A: View {
        let actions = data.map { AnyView(actions($0)) }
        let message: AnyView? = nil
        let title = Text(titleKey)
        return presenting(.alert, isPresented: isPresented) { dismiss in
            actions.map { AlertLayer(title: title, message: message, actions: $0, dismiss: dismiss) }.map { AnyView($0) }
        }
    }

    /// Presents an alert using the given data to produce the alert's content and a string variable
    /// as a title.
    @_disfavoredOverload
    nonisolated public func alert<S, A, T>(
        _ title: S,
        isPresented: Binding<Bool>,
        presenting data: T?,
        @ViewBuilder actions: (T) -> A
    ) -> some View where S: StringProtocol, A: View {
        let actions = data.map { AnyView(actions($0)) }
        let message: AnyView? = nil
        let title = Text(title)
        return presenting(.alert, isPresented: isPresented) { dismiss in
            actions.map { AlertLayer(title: title, message: message, actions: $0, dismiss: dismiss) }.map { AnyView($0) }
        }
    }

    /// Presents an alert using the given data to produce the alert's content and a text view as a
    /// title.
    nonisolated public func alert<A, T>(
        _ title: Text,
        isPresented: Binding<Bool>,
        presenting data: T?,
        @ViewBuilder actions: (T) -> A
    ) -> some View where A: View {
        let actions = data.map { AnyView(actions($0)) }
        let message: AnyView? = nil
        let title = title
        return presenting(.alert, isPresented: isPresented) { dismiss in
            actions.map { AlertLayer(title: title, message: message, actions: $0, dismiss: dismiss) }.map { AnyView($0) }
        }
    }

    /// Presents an alert with a message using the given data to produce the alert's content and a
    /// localized string key for a title.
    nonisolated public func alert<A, M, T>(
        _ titleKey: LocalizedStringKey,
        isPresented: Binding<Bool>,
        presenting data: T?,
        @ViewBuilder actions: (T) -> A,
        @ViewBuilder message: (T) -> M
    ) -> some View where A: View, M: View {
        let actions = data.map { AnyView(actions($0)) }
        let message: AnyView? = data.map { AnyView(message($0)) }
        let title = Text(titleKey)
        return presenting(.alert, isPresented: isPresented) { dismiss in
            actions.map { AlertLayer(title: title, message: message, actions: $0, dismiss: dismiss) }.map { AnyView($0) }
        }
    }

    /// Presents an alert with a message using the given data to produce the alert's content and a
    /// string variable as a title.
    @_disfavoredOverload
    nonisolated public func alert<S, A, M, T>(
        _ title: S,
        isPresented: Binding<Bool>,
        presenting data: T?,
        @ViewBuilder actions: (T) -> A,
        @ViewBuilder message: (T) -> M
    ) -> some View where S: StringProtocol, A: View, M: View {
        let actions = data.map { AnyView(actions($0)) }
        let message: AnyView? = data.map { AnyView(message($0)) }
        let title = Text(title)
        return presenting(.alert, isPresented: isPresented) { dismiss in
            actions.map { AlertLayer(title: title, message: message, actions: $0, dismiss: dismiss) }.map { AnyView($0) }
        }
    }

    /// Presents an alert with a message using the given data to produce the alert's content and a
    /// text view for a title.
    nonisolated public func alert<A, M, T>(
        _ title: Text,
        isPresented: Binding<Bool>,
        presenting data: T?,
        @ViewBuilder actions: (T) -> A,
        @ViewBuilder message: (T) -> M
    ) -> some View where A: View, M: View {
        let actions = data.map { AnyView(actions($0)) }
        let message: AnyView? = data.map { AnyView(message($0)) }
        let title = title
        return presenting(.alert, isPresented: isPresented) { dismiss in
            actions.map { AlertLayer(title: title, message: message, actions: $0, dismiss: dismiss) }.map { AnyView($0) }
        }
    }

    /// Presents an alert when an error is present.
    nonisolated public func alert<E, A>(
        isPresented: Binding<Bool>,
        error: E?,
        @ViewBuilder actions: () -> A
    ) -> some View where E: LocalizedError, A: View {
        self
    }

    /// Presents an alert with a message when an error is present.
    nonisolated public func alert<E, A, M>(
        isPresented: Binding<Bool>,
        error: E?,
        @ViewBuilder actions: (E) -> A,
        @ViewBuilder message: (E) -> M
    ) -> some View where E: LocalizedError, A: View, M: View {
        self
    }
}

// MARK: - confirmationDialog

@available(OpenSwiftUI_v3_0, *)
extension View {
    /// Presents a confirmation dialog when a given condition is true, using a localized string key
    /// for the title.
    nonisolated public func confirmationDialog<A>(
        _ titleKey: LocalizedStringKey,
        isPresented: Binding<Bool>,
        titleVisibility: Visibility = .automatic,
        @ViewBuilder actions: () -> A
    ) -> some View where A: View {
        dialog(
            title: Text(titleKey), titleVisibility: titleVisibility, isPresented: isPresented,
            actions: AnyView(actions()), message: nil
        )
    }

    /// Presents a confirmation dialog when a given condition is true, using a string variable as a
    /// title.
    @_disfavoredOverload
    nonisolated public func confirmationDialog<S, A>(
        _ title: S,
        isPresented: Binding<Bool>,
        titleVisibility: Visibility = .automatic,
        @ViewBuilder actions: () -> A
    ) -> some View where S: StringProtocol, A: View {
        dialog(
            title: Text(title), titleVisibility: titleVisibility, isPresented: isPresented,
            actions: AnyView(actions()), message: nil
        )
    }

    /// Presents a confirmation dialog when a given condition is true, using a text view for the
    /// title.
    nonisolated public func confirmationDialog<A>(
        _ title: Text,
        isPresented: Binding<Bool>,
        titleVisibility: Visibility = .automatic,
        @ViewBuilder actions: () -> A
    ) -> some View where A: View {
        dialog(
            title: title, titleVisibility: titleVisibility, isPresented: isPresented,
            actions: AnyView(actions()), message: nil
        )
    }

    /// Presents a confirmation dialog with a message when a given condition is true, using a
    /// localized string key for the title.
    nonisolated public func confirmationDialog<A, M>(
        _ titleKey: LocalizedStringKey,
        isPresented: Binding<Bool>,
        titleVisibility: Visibility = .automatic,
        @ViewBuilder actions: () -> A,
        @ViewBuilder message: () -> M
    ) -> some View where A: View, M: View {
        dialog(
            title: Text(titleKey), titleVisibility: titleVisibility, isPresented: isPresented,
            actions: AnyView(actions()), message: AnyView(message())
        )
    }

    /// Presents a confirmation dialog with a message when a given condition is true, using a string
    /// variable for the title.
    @_disfavoredOverload
    nonisolated public func confirmationDialog<S, A, M>(
        _ title: S,
        isPresented: Binding<Bool>,
        titleVisibility: Visibility = .automatic,
        @ViewBuilder actions: () -> A,
        @ViewBuilder message: () -> M
    ) -> some View where S: StringProtocol, A: View, M: View {
        dialog(
            title: Text(title), titleVisibility: titleVisibility, isPresented: isPresented,
            actions: AnyView(actions()), message: AnyView(message())
        )
    }

    /// Presents a confirmation dialog with a message when a given condition is true, using a text
    /// view for the title.
    nonisolated public func confirmationDialog<A, M>(
        _ title: Text,
        isPresented: Binding<Bool>,
        titleVisibility: Visibility = .automatic,
        @ViewBuilder actions: () -> A,
        @ViewBuilder message: () -> M
    ) -> some View where A: View, M: View {
        dialog(
            title: title, titleVisibility: titleVisibility, isPresented: isPresented,
            actions: AnyView(actions()), message: AnyView(message())
        )
    }

    /// Presents a confirmation dialog using data to produce the dialog's content and a localized
    /// string key for the title.
    nonisolated public func confirmationDialog<A, T>(
        _ titleKey: LocalizedStringKey,
        isPresented: Binding<Bool>,
        titleVisibility: Visibility = .automatic,
        presenting data: T?,
        @ViewBuilder actions: (T) -> A
    ) -> some View where A: View {
        dialog(
            title: Text(titleKey), titleVisibility: titleVisibility, isPresented: isPresented,
            actions: data.map { AnyView(actions($0)) }, message: nil
        )
    }

    /// Presents a confirmation dialog using data to produce the dialog's content and a string
    /// variable for the title.
    @_disfavoredOverload
    nonisolated public func confirmationDialog<S, A, T>(
        _ title: S,
        isPresented: Binding<Bool>,
        titleVisibility: Visibility = .automatic,
        presenting data: T?,
        @ViewBuilder actions: (T) -> A
    ) -> some View where S: StringProtocol, A: View {
        dialog(
            title: Text(title), titleVisibility: titleVisibility, isPresented: isPresented,
            actions: data.map { AnyView(actions($0)) }, message: nil
        )
    }

    /// Presents a confirmation dialog using data to produce the dialog's content and a text view
    /// for the title.
    nonisolated public func confirmationDialog<A, T>(
        _ title: Text,
        isPresented: Binding<Bool>,
        titleVisibility: Visibility = .automatic,
        presenting data: T?,
        @ViewBuilder actions: (T) -> A
    ) -> some View where A: View {
        dialog(
            title: title, titleVisibility: titleVisibility, isPresented: isPresented,
            actions: data.map { AnyView(actions($0)) }, message: nil
        )
    }

    /// Presents a confirmation dialog with a message using data to produce the dialog's content and
    /// a localized string key for the title.
    nonisolated public func confirmationDialog<A, M, T>(
        _ titleKey: LocalizedStringKey,
        isPresented: Binding<Bool>,
        titleVisibility: Visibility = .automatic,
        presenting data: T?,
        @ViewBuilder actions: (T) -> A,
        @ViewBuilder message: (T) -> M
    ) -> some View where A: View, M: View {
        dialog(
            title: Text(titleKey), titleVisibility: titleVisibility, isPresented: isPresented,
            actions: data.map { AnyView(actions($0)) }, message: data.map { AnyView(message($0)) }
        )
    }

    /// Presents a confirmation dialog with a message using data to produce the dialog's content and
    /// a string variable for the title.
    @_disfavoredOverload
    nonisolated public func confirmationDialog<S, A, M, T>(
        _ title: S,
        isPresented: Binding<Bool>,
        titleVisibility: Visibility = .automatic,
        presenting data: T?,
        @ViewBuilder actions: (T) -> A,
        @ViewBuilder message: (T) -> M
    ) -> some View where S: StringProtocol, A: View, M: View {
        dialog(
            title: Text(title), titleVisibility: titleVisibility, isPresented: isPresented,
            actions: data.map { AnyView(actions($0)) }, message: data.map { AnyView(message($0)) }
        )
    }

    /// Presents a confirmation dialog with a message using data to produce the dialog's content and
    /// a text view for the message.
    nonisolated public func confirmationDialog<A, M, T>(
        _ title: Text,
        isPresented: Binding<Bool>,
        titleVisibility: Visibility = .automatic,
        presenting data: T?,
        @ViewBuilder actions: (T) -> A,
        @ViewBuilder message: (T) -> M
    ) -> some View where A: View, M: View {
        dialog(
            title: title, titleVisibility: titleVisibility, isPresented: isPresented,
            actions: data.map { AnyView(actions($0)) }, message: data.map { AnyView(message($0)) }
        )
    }

    /// A confirmation dialog: in a regular width (an iPad) a popover under the view that presents
    /// it (DialogPopoverLayer), in a compact width an iPhone's action sheet (ActionSheetLayer).
    /// Its title is drawn when `titleVisibility` is `.visible`, as an iPhone's or an iPad's hides it
    /// otherwise.
    nonisolated func dialog(
        title: Text,
        titleVisibility: Visibility,
        isPresented: Binding<Bool>,
        actions: AnyView?,
        message: AnyView?
    ) -> some View {
        let title = titleVisibility == .visible ? title : nil
        // iOS 26 has it in a popover at its view, over it where there is room, on an iPhone too, nothing dimmed (TwentySix,
        // ios-apps-26 run 53256070733).
        return presenting(_HeadlessLook.pick(.actionSheet, glass: .popover), regularKind: .popover, isPresented: isPresented, place: PopoverPlace(edge: _HeadlessLook.pick(nil, glass: .bottom))) { context in
            guard let actions else { return nil }
            if _HeadlessLook.isGlass {
                return AnyView(GlassDialog(title: title, message: message, actions: actions, anchor: context.anchor, dismiss: context.dismiss))
            }
            guard context.isRegular else {
                return AnyView(ActionSheetLayer(title: title, message: message, actions: actions, dismiss: context.dismiss))
            }
            return AnyView(DialogPopoverLayer(
                title: title, message: message, actions: actions, anchor: context.anchor, dismiss: context.dismiss
            ))
        }
    }
}

// MARK: - popover and fullScreenCover

/// An attachment anchor for a popover.
@available(OpenSwiftUI_v1_0, *)
public enum PopoverAttachmentAnchor {
    /// The anchor point for the popover relative to the source's frame.
    case rect(Anchor<CGRect>.Source)

    /// The anchor point for the popover expressed as a unit point that describes possible
    /// alignments relative to a SwiftUI view.
    case point(UnitPoint)
}

@available(*, unavailable)
extension PopoverAttachmentAnchor: Sendable {}

@available(OpenSwiftUI_v1_0, *)
extension View {
    /// Presents a popover when a given condition is true.
    nonisolated public func popover<Content>(
        isPresented: Binding<Bool>,
        attachmentAnchor: PopoverAttachmentAnchor = .rect(.bounds),
        arrowEdge: Edge? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View where Content: View {
        popoverPresenting(isPresented: isPresented, place: PopoverPlace(anchor: attachmentAnchor, edge: arrowEdge)) { content() }
    }

    /// Presents a popover using the given item as a data source for the popover's content.
    nonisolated public func popover<Item, Content>(
        item: Binding<Item?>,
        attachmentAnchor: PopoverAttachmentAnchor = .rect(.bounds),
        arrowEdge: Edge? = nil,
        @ViewBuilder content: @escaping (Item) -> Content
    ) -> some View where Item: Identifiable, Content: View {
        popoverPresenting(isPresented: presentedBinding(item), place: PopoverPlace(anchor: attachmentAnchor, edge: arrowEdge)) { item.wrappedValue.map(content) }
    }

    /// A popover: in a regular width (an iPad) at the view that presents it; in a compact width a page
    /// sheet, as UIKit adapts a popover there (the `popover` documentation), unless its content asks not to
    /// be adapted (`presentationCompactAdaptation`).
    nonisolated func popoverPresenting<Content: View>(
        isPresented: Binding<Bool>,
        place: PopoverPlace = PopoverPlace(),
        content: @escaping () -> Content?
    ) -> some View {
        presenting(.sheet, regularKind: .popover, isPresented: isPresented, place: place) { context in
            content().map { content in
                context.isPopover
                    ? AnyView(PopoverLayer(content: content.adaptation(context), place: place, anchor: context.anchor, dismiss: context.dismiss))
                    : AnyView(SheetLayer(content: content.adaptation(context), dismiss: context.dismiss))
            }
        }
    }
}

@available(OpenSwiftUI_v2_0, *)
extension View {
    /// Presents a modal view that covers as much of the screen as possible when binding to a
    /// Boolean value you provide is true.
    nonisolated public func fullScreenCover<Content>(
        isPresented: Binding<Bool>,
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View where Content: View {
        presenting(.cover, isPresented: isPresented, onDismiss: onDismiss) { dismiss in
            AnyView(CoverLayer(content: content(), dismiss: dismiss))
        }
    }

    /// Presents a modal view that covers as much of the screen as possible using the binding you
    /// provide as a data source for the sheet's content.
    nonisolated public func fullScreenCover<Item, Content>(
        item: Binding<Item?>,
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping (Item) -> Content
    ) -> some View where Item: Identifiable, Content: View {
        presenting(.cover, isPresented: presentedBinding(item), onDismiss: onDismiss) { dismiss in
            item.wrappedValue.map { AnyView(CoverLayer(content: content($0), dismiss: dismiss)) }
        }
    }
}

// MARK: - Presentation configuration

/// Strategies for adapting a presentation to a different size class.
@available(OpenSwiftUI_v4_0, *)
public struct PresentationAdaptation: Sendable {
    enum Storage: Sendable { case automatic, none, popover, sheet, fullScreenCover }

    let storage: Storage

    /// Use the default presentation adaptation.
    public static var automatic: PresentationAdaptation { .init(storage: .automatic) }

    /// Don't adapt for the size class, if possible.
    public static var none: PresentationAdaptation { .init(storage: .none) }

    /// Prefer a popover appearance when adapting for size classes.
    public static var popover: PresentationAdaptation { .init(storage: .popover) }

    /// Prefer a sheet appearance when adapting for size classes.
    public static var sheet: PresentationAdaptation { .init(storage: .sheet) }

    /// Prefer a full-screen-cover appearance when adapting for size classes.
    public static var fullScreenCover: PresentationAdaptation { .init(storage: .fullScreenCover) }
}

@available(OpenSwiftUI_v3_0, *)
extension View {
    /// Conditionally prevents interactive dismissal of presentations like popovers, sheets, and
    /// inspectors.
    nonisolated public func interactiveDismissDisabled(_ isDisabled: Bool = true) -> some View {
        preference(key: InteractiveDismissDisabledKey.self, value: isDisabled)
    }
}

/// Whether anything a sheet shows keeps a swipe from dismissing it.
struct InteractiveDismissDisabledKey: PreferenceKey {
    static var defaultValue: Bool { false }

    static func reduce(value: inout Bool, nextValue: () -> Bool) {
        value = value || nextValue()
    }
}

@available(OpenSwiftUI_v4_0, *)
extension View {
    /// Sets the visibility of the drag indicator on top of a sheet.
    nonisolated public func presentationContentInteraction(_ behavior: PresentationContentInteraction) -> some View {
        self
    }

    /// Sets the visibility of the drag indicator on top of a sheet.
    nonisolated public func presentationDragIndicator(_ visibility: Visibility) -> some View {
        modifier(SheetSetting { $0.dragIndicator = visibility })
    }

    /// Sets the presentation background of the enclosing sheet using a shape style.
    nonisolated public func presentationBackground<S>(_ style: S) -> some View where S: ShapeStyle {
        modifier(SheetSetting { $0.background = AnyView(Rectangle().fill(style)) })
    }

    /// Sets the presentation background of the enclosing sheet to a custom view.
    nonisolated public func presentationBackground<V>(
        alignment: Alignment = .center,
        @ViewBuilder content: () -> V
    ) -> some View where V: View {
        modifier(SheetSetting { [content = content()] in $0.background = AnyView(Color.clear.background(alignment: alignment) { content }) })
    }

    /// Requests a specific presentation corner radius, when supported.
    nonisolated public func presentationCornerRadius(_ cornerRadius: CGFloat?) -> some View {
        modifier(SheetSetting { $0.cornerRadius = cornerRadius })
    }

    /// Specifies how to adapt a presentation to compact size classes.
    nonisolated public func presentationCompactAdaptation(_ adaptation: PresentationAdaptation) -> some View {
        preference(key: CompactAdaptationKey.self, value: adaptation.storage)
    }

    /// Specifies how to adapt a presentation to horizontally and vertically compact size classes.
    nonisolated public func presentationCompactAdaptation(
        horizontal horizontalAdaptation: PresentationAdaptation,
        vertical verticalAdaptation: PresentationAdaptation
    ) -> some View {
        preference(key: CompactAdaptationKey.self, value: horizontalAdaptation.storage)
    }

    /// Hands what the content asks of a compact width to who presents it.
    fileprivate func adaptation(_ context: PresentationContext) -> some View {
        onPreferenceChange(CompactAdaptationKey.self) { context.adapt($0) }
    }
}

/// What a presentation's content asks for in a compact width.
struct CompactAdaptationKey: PreferenceKey {
    static var defaultValue: PresentationAdaptation.Storage { .automatic }

    static func reduce(value: inout PresentationAdaptation.Storage, nextValue: () -> PresentationAdaptation.Storage) {
        if value == .automatic { value = nextValue() }
    }
}

/// A behavior that you can use to influence how a presentation responds to swipe gestures. Nothing resizes a
/// sheet by a swipe here.
@available(OpenSwiftUI_v4_0, *)
public struct PresentationContentInteraction: Equatable, Sendable {
    private enum Kind { case automatic, resizes, scrolls }

    private let kind: Kind

    public static var automatic: PresentationContentInteraction { .init(kind: .automatic) }

    /// A behavior that resizes the presentation first.
    public static var resizes: PresentationContentInteraction { .init(kind: .resizes) }

    /// A behavior that scrolls the content first.
    public static var scrolls: PresentationContentInteraction { .init(kind: .scrolls) }
}
