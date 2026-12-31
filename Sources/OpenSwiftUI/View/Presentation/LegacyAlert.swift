//
//  LegacyAlert.swift
//  OpenSwiftUI
//
//  Written from the public interface and documentation of SwiftUI (MIT).
//  Status: WIP, as Alert.swift. Alert, ActionSheet and the modifiers that take them leave the
//  presenting view as it is (an alert that is not presented draws nothing); a presented one is not
//  drawn yet: it needs a presentation host. PresentationMode reads "not presented" until there is one.
//

public import OpenSwiftUICore

// MARK: - Alert

/// A representation of an alert presentation.
@available(OpenSwiftUI_v1_0, *)
public struct Alert {
    var title: Text
    var message: Text?
    var primaryButton: Alert.Button
    var secondaryButton: Alert.Button?

    /// Creates an alert with one button.
    public init(title: Text, message: Text? = nil, dismissButton: Alert.Button? = nil) {
        self.title = title
        self.message = message
        self.primaryButton = dismissButton ?? .default(Text("OK"))
        self.secondaryButton = nil
    }

    /// Creates an alert with two buttons.
    public init(title: Text, message: Text? = nil, primaryButton: Alert.Button, secondaryButton: Alert.Button) {
        self.title = title
        self.message = message
        self.primaryButton = primaryButton
        self.secondaryButton = secondaryButton
    }

    /// A button representing an operation of an alert presentation.
    public struct Button {
        enum Style {
            case `default`
            case cancel
            case destructive
        }

        var style: Style
        var label: Text
        var action: (() -> Void)?

        /// Creates an alert button with the default style.
        public static func `default`(_ label: Text, action: (() -> Void)? = {}) -> Alert.Button {
            Button(style: .default, label: label, action: action)
        }

        /// Creates an alert button that indicates cancellation, with a custom label.
        public static func cancel(_ label: Text, action: (() -> Void)? = {}) -> Alert.Button {
            Button(style: .cancel, label: label, action: action)
        }

        /// Creates an alert button that indicates cancellation, with a system-provided label.
        public static func cancel(_ action: (() -> Void)? = {}) -> Alert.Button {
            Button(style: .cancel, label: Text("Cancel"), action: action)
        }

        /// Creates an alert button with a style that indicates a destructive action.
        public static func destructive(_ label: Text, action: (() -> Void)? = {}) -> Alert.Button {
            Button(style: .destructive, label: label, action: action)
        }
    }
}

@available(*, unavailable)
extension Alert: Sendable {}

@available(*, unavailable)
extension Alert.Button: Sendable {}

// MARK: - ActionSheet

/// A representation of an action sheet presentation.
@available(OpenSwiftUI_v1_0, *)
public struct ActionSheet {
    var title: Text
    var message: Text?
    var buttons: [ActionSheet.Button]

    /// Creates an action sheet with the provided buttons.
    public init(title: Text, message: Text? = nil, buttons: [ActionSheet.Button] = [.cancel()]) {
        self.title = title
        self.message = message
        self.buttons = buttons
    }

    /// A button representing an operation of an action sheet presentation.
    public typealias Button = Alert.Button
}

@available(*, unavailable)
extension ActionSheet: Sendable {}

// MARK: - View + alert, actionSheet

@available(OpenSwiftUI_v1_0, *)
extension View {
    /// Presents an alert to the user.
    nonisolated public func alert(isPresented: Binding<Bool>, content: () -> Alert) -> some View {
        // Made only once it is to be shown: an app's closure may count on what it needs being there by then.
        let alert = isPresented.wrappedValue ? content() : nil
        return presenting(.alert, isPresented: isPresented) { dismiss in alert?.layer(dismiss: dismiss) }
    }

    /// Presents an alert to the user, using the item as its data source.
    nonisolated public func alert<Item>(
        item: Binding<Item?>,
        content: (Item) -> Alert
    ) -> some View where Item: Identifiable {
        let alert = item.wrappedValue.map(content)
        return presenting(.alert, isPresented: presentedBinding(item)) { dismiss in alert?.layer(dismiss: dismiss) }
    }

    /// Presents an action sheet when a given condition is true.
    nonisolated public func actionSheet(isPresented: Binding<Bool>, content: () -> ActionSheet) -> some View {
        actionSheet(isPresented.wrappedValue ? content() : nil, isPresented: isPresented)
    }

    /// Presents an action sheet using the given item as a data source.
    nonisolated public func actionSheet<T>(
        item: Binding<T?>,
        content: (T) -> ActionSheet
    ) -> some View where T: Identifiable {
        actionSheet(item.wrappedValue.map(content), isPresented: presentedBinding(item))
    }

    /// The older spelling of a confirmation dialog whose title is shown.
    nonisolated private func actionSheet(_ sheet: ActionSheet?, isPresented: Binding<Bool>) -> some View {
        dialog(
            title: sheet?.title ?? Text(verbatim: ""), titleVisibility: .visible, isPresented: isPresented,
            actions: sheet.map { AnyView(AlertLegacyButtons(buttons: $0.buttons)) },
            message: sheet?.message.map { AnyView($0) }
        )
    }
}

// MARK: - PresentationMode

/// An indication whether a view is currently presented by another view.
@available(OpenSwiftUI_v1_0, *)
public struct PresentationMode {
    /// Indicates whether a view is currently presented.
    public private(set) var isPresented: Bool

    init(isPresented: Bool) {
        self.isPresented = isPresented
    }

    /// Dismisses the view if it is currently presented.
    public mutating func dismiss() {
        isPresented = false
    }
}

@available(*, unavailable)
extension PresentationMode: Sendable {}

private struct PresentationModeKey: EnvironmentKey {
    static var defaultValue: Binding<PresentationMode> {
        .constant(PresentationMode(isPresented: false))
    }
}

@available(OpenSwiftUI_v1_0, *)
extension EnvironmentValues {
    /// A binding to the current presentation mode of the view associated with this environment.
    public internal(set) var presentationMode: Binding<PresentationMode> {
        get { self[PresentationModeKey.self] }
        set { self[PresentationModeKey.self] = newValue }
    }
}
