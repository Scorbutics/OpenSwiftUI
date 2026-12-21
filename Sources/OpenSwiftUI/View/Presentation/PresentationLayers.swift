//
//  PresentationLayers.swift
//  OpenSwiftUI
//
//  Status: WIP. What a sheet and an alert draw once presented, and how they reach the window: each
//  presenting modifier hands its layer to the headless renderer's root (OpenSwiftUICore's
//  HeadlessPresentationRoot), which draws it over the app and moves it as the oracle's presentations
//  move. Where no root presents (a view rendered to fit, as the oracle's snapshots of a view are), what
//  is presented is not drawn.

import Foundation
import OpenSwiftUICore

/// Presents a layer over the window while `isPresented` is true.
struct PresentationModifier: ViewModifier {
    var kind: PresentedLayer.Kind
    var isPresented: Binding<Bool>
    var onDismiss: (() -> Void)?
    /// The layer, given how it dismisses itself; nil when there is nothing to present.
    var layer: (_ dismiss: DismissAction) -> AnyView?

    @State
    private var id = PresentationCounters.nextID()

    func body(content: Content) -> some View {
        let binding = isPresented
        let dismiss = DismissAction { binding.wrappedValue = false }
        let presented = isPresented.wrappedValue
            ? layer(dismiss).map {
                PresentedLayer(id: id, kind: kind, version: PresentationCounters.nextVersion(), view: $0)
            }
            : nil
        content
            .transformPreference(PresentedLayersKey.self) { layers in
                if let presented { layers.append(presented) }
            }
            .onChange(of: isPresented.wrappedValue) { wasPresented, isPresented in
                if wasPresented, !isPresented { onDismiss?() }
            }
    }
}

enum PresentationCounters {
    nonisolated(unsafe) private static var lastID = 0
    nonisolated(unsafe) private static var lastVersion = 0

    static func nextID() -> Int {
        lastID += 1
        return lastID
    }

    static func nextVersion() -> Int {
        lastVersion += 1
        return lastVersion
    }
}

extension View {
    func presenting(
        _ kind: PresentedLayer.Kind,
        isPresented: Binding<Bool>,
        onDismiss: (() -> Void)? = nil,
        layer: @escaping (DismissAction) -> AnyView?
    ) -> some View {
        modifier(PresentationModifier(kind: kind, isPresented: isPresented, onDismiss: onDismiss, layer: layer))
    }
}

/// A binding to whether an optional item is presented: setting it false clears the item.
func presentedBinding<Item>(_ item: Binding<Item?>) -> Binding<Bool> {
    Binding(
        get: { item.wrappedValue != nil },
        set: { if !$0 { item.wrappedValue = nil } }
    )
}

// MARK: - Sheet

/// A page sheet as an iPhone presents it: from 10 points under the window's top safe area to the
/// window's bottom, its full width (SheetMotionProbe, capture 50736231446: the sheet's view rests at
/// 0, 72, 402 × 802 in a 402 × 874 window with a 62-point top safe area), its top corners rounded, on
/// the system background. Its content keeps the window's bottom safe area and has no top one.
struct SheetLayer<Content: View>: View {
    var content: Content
    var dismiss: DismissAction

    /// The sheet's top corner radius.
    static var cornerRadius: CGFloat { 10 }

    var body: some View {
        ZStack(alignment: .top) {
            // The whole window is the sheet's: a touch over the receded presenter reaches nothing.
            Color.clear
                .contentShape(Rectangle())
                .ignoresSafeArea()
            ZStack(alignment: .top) {
                UnevenRoundedRectangle(topLeadingRadius: Self.cornerRadius, topTrailingRadius: Self.cornerRadius)
                    .fill(.background)
                    .ignoresSafeArea(edges: .bottom)
                content
                    .environment(\.dismiss, dismiss)
                    .environment(\.isPresented, true)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(.top, PresentedLayer.sheetTopGap)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
        }
    }
}

// MARK: - Alert

/// An alert as an iPhone draws it: the window dimmed, and centered over it a 270-point card with its
/// title and message over its buttons (SheetMotionProbe, capture 50736231446: an alert with a title,
/// a one-line message and one button rests at 66, 389, 270 × 124.33 in a 402 × 874 window).
struct AlertLayer: View {
    var title: Text
    var message: AnyView?
    var actions: AnyView
    var dismiss: DismissAction

    var body: some View {
        ZStack {
            // Dims the window, and takes every touch outside the alert.
            Color.black.opacity(0.2)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .accessibilityHidden(true)
            VStack(spacing: 0) {
                VStack(spacing: 2) {
                    title
                        .font(.headline)
                    if let message {
                        message
                            .font(.footnote)
                    }
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16)
                .padding(.vertical, 20)
                .frame(maxWidth: .infinity)
                // Styled before they are split into buttons: a subview keeps what its own view was given.
                AlertButtons(actions: AnyView(
                    actions
                        .buttonStyle(AlertButtonStyle(dismiss: dismiss))
                        .environment(\.afterButtonAction, dismiss)
                ))
            }
            .frame(width: 270)
            // The oracle's alert view: corner 13, continuous.
            .background(Color(white: 0.95, opacity: 0.94), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            .accessibilityElement(children: .contain)
        }
        .environment(\.isPresented, true)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }
}

/// An alert's buttons: two side by side, any other number stacked, each under a hairline.
private struct AlertButtons: View {
    var actions: AnyView

    var body: some View {
        Group(subviews: actions) { buttons in
            if buttons.isEmpty {
                Button("OK") {}
            } else if buttons.count == 2 {
                VStack(spacing: 0) {
                    AlertHairline(axis: .horizontal)
                    HStack(spacing: 0) {
                        buttons[0]
                        AlertHairline(axis: .vertical)
                        buttons[1]
                    }
                }
            } else {
                VStack(spacing: 0) {
                    ForEach(buttons) { button in
                        AlertHairline(axis: .horizontal)
                        button
                    }
                }
            }
        }
    }
}

private struct AlertHairline: View {
    var axis: Axis

    @Environment(\.displayScale)
    private var scale

    var body: some View {
        let width = 1 / max(scale, 1)
        Color(white: 0, opacity: 0.2)
            .frame(width: axis == .vertical ? width : nil, height: axis == .horizontal ? width : nil)
    }
}

/// An alert's button: 44 points tall, its label in the body font and the tint, bold when it cancels,
/// red when it destroys; tapped (or pressed by a screen reader), it acts and dismisses the alert.
private struct AlertButtonStyle: PrimitiveButtonStyle {
    var dismiss: DismissAction

    func makeBody(configuration: Configuration) -> some View {
        let role = configuration.role
        Button {
            configuration.trigger()
            dismiss()
        } label: {
            configuration.label
                .font(role == .cancel ? .body.weight(.semibold) : .body)
                .foregroundStyle(role == .destructive ? AnyShapeStyle(Color.red) : AnyShapeStyle(.tint))
                .lineLimit(1)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(AlertButtonLook())
    }
}

/// The label as it is, and a light gray behind it while pressed.
private struct AlertButtonLook: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? Color(white: 0, opacity: 0.08) : Color.clear)
    }
}

extension Alert {
    /// The alert as an alert's title, message and buttons are drawn.
    func layer(dismiss: DismissAction) -> AnyView {
        let buttons = [primaryButton] + (secondaryButton.map { [$0] } ?? [])
        return AnyView(AlertLayer(
            title: title,
            message: message.map { AnyView($0) },
            actions: AnyView(AlertLegacyButtons(buttons: buttons)),
            dismiss: dismiss
        ))
    }
}

/// An `Alert`'s buttons, as an alert's actions.
private struct AlertLegacyButtons: View {
    var buttons: [Alert.Button]

    var body: some View {
        ForEach(Array(buttons.enumerated()), id: \.offset) { _, button in
            let action = button.action
            Button(role: button.role, action: { action?() }, label: { button.label })
        }
    }
}

extension Alert.Button {
    var role: ButtonRole? {
        switch style {
        case .default: nil
        case .cancel: .cancel
        case .destructive: .destructive
        }
    }
}

private struct AfterButtonActionKey: EnvironmentKey {
    static var defaultValue: DismissAction? { nil }
}

extension EnvironmentValues {
    /// What a button's action is followed by: an alert's buttons dismiss it, whichever way they are
    /// pressed.
    var afterButtonAction: DismissAction? {
        get { self[AfterButtonActionKey.self] }
        set { self[AfterButtonActionKey.self] = newValue }
    }
}
