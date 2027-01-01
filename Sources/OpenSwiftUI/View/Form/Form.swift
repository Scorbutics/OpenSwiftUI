//
//  Form.swift
//  OpenSwiftUI
//
//  Written from the public interface and documentation of SwiftUI (MIT), and the oracle's outputs
//  (motu, oracle/): a form is drawn as an inset grouped list, row for row.
//  Status: the grouped style (iOS's automatic one); the columns style stacks its content.
//

@_spi(ForOpenSwiftUIOnly)
public import OpenSwiftUICore

// MARK: - Form

/// A container for grouping controls used for data entry, such as in settings or inspectors.
@available(OpenSwiftUI_v1_0, *)
@MainActor
@preconcurrency
public struct Form<Content>: View where Content: View {
    let content: Content

    @Environment(\.formStyle) private var style

    /// Creates a form with the provided content.
    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        style.makeBody(FormStyleConfiguration(content: .init(view: AnyView(content))))
    }
}

extension Form {
    /// One view, whatever its body is made of: what holds it does not read it before it shows it.
    nonisolated public static func _makeViewList(view: _GraphValue<Self>, inputs: _ViewListInputs) -> _ViewListOutputs {
        .unaryViewList(view: view, inputs: inputs)
    }

    nonisolated public static func _viewListCount(inputs: _ViewListCountInputs) -> Int? { 1 }
}

@available(*, unavailable)
extension Form: Sendable {}

// MARK: - FormStyle

/// The appearance and behavior of a form.
@available(OpenSwiftUI_v4_0, *)
@MainActor
@preconcurrency
public protocol FormStyle {
    /// A view that represents the appearance and interaction of a form.
    associatedtype Body: View

    /// Creates a view that represents the body of a form.
    @ViewBuilder
    func makeBody(configuration: Configuration) -> Body

    /// The properties of a form instance.
    typealias Configuration = FormStyleConfiguration
}

/// The properties of a form instance.
@available(OpenSwiftUI_v4_0, *)
@MainActor
@preconcurrency
public struct FormStyleConfiguration {
    /// A type-erased content of a form.
    public struct Content: View {
        let view: AnyView

        public var body: some View { view }
    }

    /// A view that is the content of the form.
    public let content: Content
}

@available(*, unavailable)
extension FormStyleConfiguration: Sendable {}

/// A style, erased.
struct AnyFormStyle {
    let makeBody: @MainActor (FormStyleConfiguration) -> AnyView

    init<S: FormStyle>(_ style: S) {
        makeBody = { AnyView(style.makeBody(configuration: $0)) }
    }
}

private struct FormStyleKey: EnvironmentKey {
    static var defaultValue: AnyFormStyle { MainActor.assumeIsolated { AnyFormStyle(GroupedFormStyle()) } }
}

extension EnvironmentValues {
    var formStyle: AnyFormStyle {
        get { self[FormStyleKey.self] }
        set { self[FormStyleKey.self] = newValue }
    }
}

@available(OpenSwiftUI_v4_0, *)
extension View {
    /// Sets the style for forms in a view hierarchy.
    nonisolated public func formStyle<S>(_ style: S) -> some View where S: FormStyle {
        environment(\.formStyle, MainActor.assumeIsolated { AnyFormStyle(style) })
    }
}

// MARK: - The styles

/// The default form style.
@available(OpenSwiftUI_v4_0, *)
public struct AutomaticFormStyle: FormStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        GroupedFormStyle().makeBody(configuration: configuration)
    }
}

/// A form style with grouped rows.
@available(OpenSwiftUI_v4_0, *)
public struct GroupedFormStyle: FormStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        StaticIf(IsInStack.self) { ListBody(content: configuration.content) } else: { ListBody(content: configuration.content, isInStack: false) }
    }
}

/// A non-scrolling form style with a trailing aligned column of labels next to a leading aligned
/// column of values.
@available(OpenSwiftUI_v4_0, *)
public struct ColumnsFormStyle: FormStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading) {
            configuration.content
        }
    }
}

@available(OpenSwiftUI_v4_0, *)
extension FormStyle where Self == AutomaticFormStyle {
    /// The default form style.
    @MainActor @preconcurrency public static var automatic: AutomaticFormStyle { .init() }
}

@available(OpenSwiftUI_v4_0, *)
extension FormStyle where Self == GroupedFormStyle {
    /// A form style with grouped rows.
    @MainActor @preconcurrency public static var grouped: GroupedFormStyle { .init() }
}

@available(OpenSwiftUI_v4_0, *)
extension FormStyle where Self == ColumnsFormStyle {
    /// A non-scrolling form style with a trailing aligned column of labels next to a leading
    /// aligned column of values.
    @MainActor @preconcurrency public static var columns: ColumnsFormStyle { .init() }
}
