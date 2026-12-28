//
//  ColorPicker.swift
//  OpenSwiftUI
//
//  Status: WIP. The phone's color well at rest (motu oracle, ApiCases
//  `ColorPicker.init(_:selection:supportsOpacity:)`, capture 50570961671): its label leading, then
//  trailing a 28-point ring of the hues, a 22-point white disc in it and an 18-point disc of the
//  selected color. The ring's hues are the capture's, read every 30 degrees. Tapping opens
//  ColorSheet.swift's sheet. The color's spoken name ("cyan blue") is not implemented.

public import Foundation
public import OpenCoreGraphicsShims
public import OpenSwiftUICore

// MARK: - ColorPicker

/// A control used to select a color from the system color picker UI.
@available(OpenSwiftUI_v2_0, *)
@available(tvOS, unavailable)
@available(watchOS, unavailable)
public struct ColorPicker<Label>: View where Label: View {
    var selection: Binding<Color>
    var supportsOpacity: Bool
    var label: Label

    /// Creates an instance that selects a color.
    nonisolated public init(selection: Binding<Color>, supportsOpacity: Bool = true, @ViewBuilder label: () -> Label) {
        self.selection = selection
        self.supportsOpacity = supportsOpacity
        self.label = label()
    }

    @State private var isChoosing = false

    public var body: some View {
        #if canImport(Darwin)
        control
        #else
        control
            .accessibilityAction { isChoosing = true }
            .sheet(isPresented: $isChoosing) {
                ColorSheet(selection: selection, supportsOpacity: supportsOpacity, title: label) { isChoosing = false }
                    .presentationDetents([.height(ColorSheet<Label>.height)])
            }
        #endif
    }

    private var control: some View {
        LabeledContent {
            ColorWell(color: selection.wrappedValue)
                .contentShape(Circle())
                .onTapGesture { isChoosing = true }
        } label: {
            label
        }
        .accessibilityElement(children: .combine)
    }
}

@available(*, unavailable)
extension ColorPicker: Sendable {}

@available(OpenSwiftUI_v2_0, *)
@available(tvOS, unavailable)
@available(watchOS, unavailable)
extension ColorPicker {
    /// Creates an instance that selects a color.
    nonisolated public init(selection: Binding<CGColor>, supportsOpacity: Bool = true, @ViewBuilder label: () -> Label) {
        self.init(selection: Binding<Color>(cgColor: selection), supportsOpacity: supportsOpacity, label: label)
    }
}

@available(OpenSwiftUI_v2_0, *)
@available(tvOS, unavailable)
@available(watchOS, unavailable)
extension ColorPicker where Label == Text {
    /// Creates a color picker with a text label generated from a title string key.
    nonisolated public init(_ titleKey: LocalizedStringKey, selection: Binding<Color>, supportsOpacity: Bool = true) {
        self.init(selection: selection, supportsOpacity: supportsOpacity) { Text(titleKey) }
    }

    /// Creates a color picker with a text label generated from a title string.
    @_disfavoredOverload
    nonisolated public init<S>(_ title: S, selection: Binding<Color>, supportsOpacity: Bool = true) where S: StringProtocol {
        self.init(selection: selection, supportsOpacity: supportsOpacity) { Text(title) }
    }

    /// Creates a color picker with a text label generated from a title string key.
    nonisolated public init(_ titleKey: LocalizedStringKey, selection: Binding<CGColor>, supportsOpacity: Bool = true) {
        self.init(selection: selection, supportsOpacity: supportsOpacity) { Text(titleKey) }
    }

    /// Creates a color picker with a text label generated from a title string.
    @_disfavoredOverload
    nonisolated public init<S>(_ title: S, selection: Binding<CGColor>, supportsOpacity: Bool = true) where S: StringProtocol {
        self.init(selection: selection, supportsOpacity: supportsOpacity) { Text(title) }
    }
}

extension Binding where Value == Color {
    fileprivate init(cgColor: Binding<CGColor>) {
        self.init(
            get: { Color(cgColor: cgColor.wrappedValue) },
            set: { color in
                if let value = color.cgColor { cgColor.wrappedValue = value }
            }
        )
    }
}

// MARK: - ColorWell

private struct ColorWell: View {
    var color: Color

    static let size: CGFloat = 28

    static let gap: CGFloat = 22

    static let swatch: CGFloat = 18

    /// The ring every 30 degrees, clockwise from its trailing edge.
    static let hues: [Color] = [
        (232, 79, 73), (203, 73, 162), (161, 74, 218), (111, 82, 231), (86, 159, 231), (73, 209, 197),
        (77, 232, 137), (118, 231, 93), (170, 228, 73), (223, 227, 72), (232, 189, 74), (232, 138, 74),
        (232, 79, 73),
    ].map { Color(red: $0.0 / 255, green: $0.1 / 255, blue: $0.2 / 255) }

    var body: some View {
        ZStack {
            Circle()
                .fill(AngularGradient(colors: Self.hues, center: .center))
                .frame(width: Self.size, height: Self.size)
            Circle()
                .fill(Color.white)
                .frame(width: Self.gap, height: Self.gap)
            Circle()
                .fill(color)
                .frame(width: Self.swatch, height: Self.swatch)
        }
    }
}
