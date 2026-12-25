//
//  DatePicker.swift
//  OpenSwiftUI
//
//  Status: WIP. The phone's compact date picker at rest (motu oracle, ApiCases
//  `DatePicker.init(_:selection:displayedComponents:)`, capture 50331892333): its label leading,
//  then trailing a button for the date ("Jan 1, 1970": medium date) and one for the time
//  ("12:00 AM": short time), 4 apart, each its text (body, primary) 12 in from the sides and 7 from
//  top and bottom on a rounded fill, each a button element read by its text. Dates are set in the
//  environment's locale, calendar and time zone. Tapping (the calendar and wheels it opens) and the
//  graphical style's own look are not implemented: it draws the compact one. The wheel style: DateWheels.swift.

public import Foundation
public import OpenSwiftUICore

// MARK: - DatePicker

/// A control for selecting an absolute date.
@available(OpenSwiftUI_v1_0, *)
@available(tvOS, unavailable)
public struct DatePicker<Label>: View where Label: View {
    public typealias Components = DatePickerComponents

    var selection: Binding<Date>
    var minimumDate: Date?
    var maximumDate: Date?
    var displayedComponents: Components
    var label: Label

    init(selection: Binding<Date>, minimumDate: Date?, maximumDate: Date?, displayedComponents: Components, label: Label) {
        self.selection = selection
        self.minimumDate = minimumDate
        self.maximumDate = maximumDate
        self.displayedComponents = displayedComponents
        self.label = label
    }

    public var body: some View {
        DatePickerStyleBody(configuration: DatePickerStyleConfiguration(
            label: DatePickerStyleConfiguration.Label(base: AnyView(label)),
            selection: selection,
            minimumDate: minimumDate,
            maximumDate: maximumDate,
            displayedComponents: displayedComponents
        ))
    }
}

@available(*, unavailable)
extension DatePicker: Sendable {}

@available(OpenSwiftUI_v1_0, *)
@available(tvOS, unavailable)
extension DatePicker {
    nonisolated public init(selection: Binding<Date>, displayedComponents: Components = [.hourAndMinute, .date], @ViewBuilder label: () -> Label) {
        self.init(selection: selection, minimumDate: nil, maximumDate: nil, displayedComponents: displayedComponents, label: label())
    }

    nonisolated public init(selection: Binding<Date>, in range: ClosedRange<Date>, displayedComponents: Components = [.hourAndMinute, .date], @ViewBuilder label: () -> Label) {
        self.init(selection: selection, minimumDate: range.lowerBound, maximumDate: range.upperBound, displayedComponents: displayedComponents, label: label())
    }

    nonisolated public init(selection: Binding<Date>, in range: PartialRangeFrom<Date>, displayedComponents: Components = [.hourAndMinute, .date], @ViewBuilder label: () -> Label) {
        self.init(selection: selection, minimumDate: range.lowerBound, maximumDate: nil, displayedComponents: displayedComponents, label: label())
    }

    nonisolated public init(selection: Binding<Date>, in range: PartialRangeThrough<Date>, displayedComponents: Components = [.hourAndMinute, .date], @ViewBuilder label: () -> Label) {
        self.init(selection: selection, minimumDate: nil, maximumDate: range.upperBound, displayedComponents: displayedComponents, label: label())
    }
}

@available(OpenSwiftUI_v1_0, *)
@available(tvOS, unavailable)
extension DatePicker where Label == Text {
    nonisolated public init(_ titleKey: LocalizedStringKey, selection: Binding<Date>, displayedComponents: Components = [.hourAndMinute, .date]) {
        self.init(selection: selection, displayedComponents: displayedComponents) { Text(titleKey) }
    }

    nonisolated public init(_ titleKey: LocalizedStringKey, selection: Binding<Date>, in range: ClosedRange<Date>, displayedComponents: Components = [.hourAndMinute, .date]) {
        self.init(selection: selection, in: range, displayedComponents: displayedComponents) { Text(titleKey) }
    }

    nonisolated public init(_ titleKey: LocalizedStringKey, selection: Binding<Date>, in range: PartialRangeFrom<Date>, displayedComponents: Components = [.hourAndMinute, .date]) {
        self.init(selection: selection, in: range, displayedComponents: displayedComponents) { Text(titleKey) }
    }

    nonisolated public init(_ titleKey: LocalizedStringKey, selection: Binding<Date>, in range: PartialRangeThrough<Date>, displayedComponents: Components = [.hourAndMinute, .date]) {
        self.init(selection: selection, in: range, displayedComponents: displayedComponents) { Text(titleKey) }
    }

    @_disfavoredOverload
    nonisolated public init<S>(_ title: S, selection: Binding<Date>, displayedComponents: Components = [.hourAndMinute, .date]) where S: StringProtocol {
        self.init(selection: selection, displayedComponents: displayedComponents) { Text(title) }
    }

    @_disfavoredOverload
    nonisolated public init<S>(_ title: S, selection: Binding<Date>, in range: ClosedRange<Date>, displayedComponents: Components = [.hourAndMinute, .date]) where S: StringProtocol {
        self.init(selection: selection, in: range, displayedComponents: displayedComponents) { Text(title) }
    }

    @_disfavoredOverload
    nonisolated public init<S>(_ title: S, selection: Binding<Date>, in range: PartialRangeFrom<Date>, displayedComponents: Components = [.hourAndMinute, .date]) where S: StringProtocol {
        self.init(selection: selection, in: range, displayedComponents: displayedComponents) { Text(title) }
    }

    @_disfavoredOverload
    nonisolated public init<S>(_ title: S, selection: Binding<Date>, in range: PartialRangeThrough<Date>, displayedComponents: Components = [.hourAndMinute, .date]) where S: StringProtocol {
        self.init(selection: selection, in: range, displayedComponents: displayedComponents) { Text(title) }
    }
}

// MARK: - DatePickerComponents

@available(OpenSwiftUI_v1_0, *)
@available(tvOS, unavailable)
public struct DatePickerComponents: OptionSet, Sendable {
    public let rawValue: UInt

    public init(rawValue: UInt) {
        self.rawValue = rawValue
    }

    /// Displays hour and minute components based on the locale.
    public static let hourAndMinute = DatePickerComponents(rawValue: 1 << 0)

    /// Displays day, month, and year based on the locale.
    public static let date = DatePickerComponents(rawValue: 1 << 1)
}

// MARK: - DatePickerStyle

/// A type that specifies the appearance and interaction of all date pickers
/// within a view hierarchy.
@available(OpenSwiftUI_v1_0, *)
@available(tvOS, unavailable)
@MainActor
@preconcurrency
public protocol DatePickerStyle {
    associatedtype Body: View

    /// Returns the appearance and interaction content for a `DatePicker`.
    @ViewBuilder
    func makeBody(configuration: Configuration) -> Body

    typealias Configuration = DatePickerStyleConfiguration
}

/// The properties of a `DatePicker`.
@available(OpenSwiftUI_v4_0, *)
@available(tvOS, unavailable)
public struct DatePickerStyleConfiguration {
    /// A type-erased label of a `DatePicker`.
    @MainActor
    @preconcurrency
    public struct Label: View {
        var base: AnyView

        public var body: some View { base }
    }

    /// A description of the `DatePicker`.
    public let label: Label

    /// The date value being displayed and selected.
    @Binding public var selection: Date

    /// The oldest selectable date.
    public var minimumDate: Date?

    /// The most recent selectable date.
    public var maximumDate: Date?

    /// The date components that the user is able to view and edit.
    public var displayedComponents: DatePickerComponents

    init(label: Label, selection: Binding<Date>, minimumDate: Date?, maximumDate: Date?, displayedComponents: DatePickerComponents) {
        self.label = label
        _selection = selection
        self.minimumDate = minimumDate
        self.maximumDate = maximumDate
        self.displayedComponents = displayedComponents
    }
}

@available(*, unavailable)
extension DatePickerStyleConfiguration: Sendable {}

@available(*, unavailable)
extension DatePickerStyleConfiguration.Label: Sendable {}

@available(OpenSwiftUI_v1_0, *)
@available(tvOS, unavailable)
extension View {
    /// Sets the style for date pickers within this view.
    nonisolated public func datePickerStyle<S>(_ style: S) -> some View where S: DatePickerStyle {
        environment(\.datePickerStyle, AnyDatePickerStyle(style))
    }
}

// MARK: - Styles

/// The default style for date pickers: on iPhone, the compact one.
@available(OpenSwiftUI_v1_0, *)
@available(tvOS, unavailable)
public struct DefaultDatePickerStyle: DatePickerStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        CompactDatePickerStyle().makeBody(configuration: configuration)
    }
}

@available(OpenSwiftUI_v1_0, *)
@available(tvOS, unavailable)
extension DatePickerStyle where Self == DefaultDatePickerStyle {
    public static var automatic: DefaultDatePickerStyle { .init() }
}

/// A date picker style that displays the components in a compact, textual format.
@available(OpenSwiftUI_v2_0, *)
@available(tvOS, unavailable)
public struct CompactDatePickerStyle: DatePickerStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        LabeledContent {
            CompactDateButtons(configuration: configuration)
        } label: {
            configuration.label
        }
    }
}

@available(OpenSwiftUI_v2_0, *)
@available(tvOS, unavailable)
extension DatePickerStyle where Self == CompactDatePickerStyle {
    public static var compact: CompactDatePickerStyle { .init() }
}

/// A date picker style that displays an interactive calendar or clock (not drawn yet: the compact
/// look).
@available(OpenSwiftUI_v2_0, *)
@available(tvOS, unavailable)
public struct GraphicalDatePickerStyle: DatePickerStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        CompactDatePickerStyle().makeBody(configuration: configuration)
    }
}

@available(OpenSwiftUI_v2_0, *)
@available(tvOS, unavailable)
extension DatePickerStyle where Self == GraphicalDatePickerStyle {
    public static var graphical: GraphicalDatePickerStyle { .init() }
}

/// A date picker style that displays each component as columns in a
/// scrollable wheel.
@available(OpenSwiftUI_v1_0, *)
@available(macOS, unavailable)
@available(tvOS, unavailable)
public struct WheelDatePickerStyle: DatePickerStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        #if canImport(Darwin)
        CompactDatePickerStyle().makeBody(configuration: configuration)
        #else
        // The wheels are as wide as they are, 320 points, their label before them.
        HStack {
            configuration.label
            DateWheels(configuration: configuration)
        }
        #endif
    }
}

@available(OpenSwiftUI_v1_0, *)
@available(macOS, unavailable)
@available(tvOS, unavailable)
extension DatePickerStyle where Self == WheelDatePickerStyle {
    public static var wheel: WheelDatePickerStyle { .init() }
}

// MARK: - Style plumbing

struct AnyDatePickerStyle {
    var makeBody: @MainActor (DatePickerStyleConfiguration) -> AnyView

    init<S: DatePickerStyle>(_ style: S) {
        makeBody = { AnyView(style.makeBody(configuration: $0)) }
    }
}

private struct DatePickerStyleKey: EnvironmentKey {
    static var defaultValue: AnyDatePickerStyle? { nil }
}

extension EnvironmentValues {
    var datePickerStyle: AnyDatePickerStyle? {
        get { self[DatePickerStyleKey.self] }
        set { self[DatePickerStyleKey.self] = newValue }
    }
}

private struct DatePickerStyleBody: View {
    var configuration: DatePickerStyleConfiguration

    @Environment(\.datePickerStyle)
    private var style

    var body: some View {
        if let style {
            style.makeBody(configuration)
        } else {
            DefaultDatePickerStyle().makeBody(configuration: configuration)
        }
    }
}

/// The compact style's buttons: the date's, then the time's.
private struct CompactDateButtons: View {
    var configuration: DatePickerStyleConfiguration

    @Environment(\.locale)
    private var locale

    @Environment(\.calendar)
    private var calendar

    @Environment(\.timeZone)
    private var timeZone

    var body: some View {
        HStack(spacing: 4) {
            if configuration.displayedComponents.contains(.date) {
                button(formatted(date: .medium, time: .none))
            }
            if configuration.displayedComponents.contains(.hourAndMinute) {
                button(formatted(date: .none, time: .short))
            }
        }
        .fixedSize()
    }

    private func formatted(date: DateFormatter.Style, time: DateFormatter.Style) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.timeZone = timeZone
        formatter.dateStyle = date
        formatter.timeStyle = time
        return formatter.string(from: configuration.selection)
    }

    private func button(_ text: String) -> some View {
        Text(verbatim: text)
            // Its own colour, not a form's for its values (KnotClock's sheet on iOS, ios-apps run 51817837496).
            .foregroundStyle(Color.primary)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 8 + 1.0 / 3, style: .continuous)
                    .fill(Color(red: 118 / 255, green: 118 / 255, blue: 128 / 255, opacity: 0.12))
            )
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
    }
}
