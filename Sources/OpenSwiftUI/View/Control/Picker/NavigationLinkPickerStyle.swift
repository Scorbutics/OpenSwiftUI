//
//  NavigationLinkPickerStyle.swift
//  OpenSwiftUI
//
//  Audited for 6.5.4
//  Status: WIP
//  ID: DE82FA60EC7A32A5F4EFD675A5D449D6 (SwiftUI)

import OpenAttributeGraphShims
@_spi(ForOpenSwiftUIOnly)
public import OpenSwiftUICore

// MARK: - PickerStyle + NavigationLink [TBA]

@available(OpenSwiftUI_v4_0, *)
@available(macOS, unavailable)
extension PickerStyle where Self == NavigationLinkPickerStyle {
    /// A picker style represented by a navigation link that presents the options
    /// by pushing a List-style picker view.
    ///
    /// In navigation stacks, prefer the default ``PickerStyle/menu`` style.
    /// Consider the navigation link style when you have a large number of
    /// options or your design is better expressed by pushing onto a stack.
    ///
    /// To apply this style to a picker, or to a view that contains pickers,
    /// use the ``View/pickerStyle(_:)`` modifier.
    @_alwaysEmitIntoClient
    public static var navigationLink: NavigationLinkPickerStyle { .init() }
}

// MARK: - NavigationLinkPickerStyle [TBA]

/// A picker style represented by a navigation link that presents the options
/// by pushing a List-style picker view.
///
/// In navigation stacks, prefer the default ``PickerStyle/menu`` style.
/// Consider the navigation link style when you have a large number of
/// options or your design is better expressed by pushing onto a stack.
///
/// You can also use ``PickerStyle/navigationLink`` to construct this style.
@available(OpenSwiftUI_v4_0, *)
@available(macOS, unavailable)
public struct NavigationLinkPickerStyle: PickerStyle {
    var labelAxis: Axis?

    /// Creates a navigation link picker style.
    public init() {
        labelAxis = nil
    }

    public static func _makeView<SelectionValue>(
        value: _GraphValue<_PickerValue<Self, SelectionValue>>,
        inputs: _ViewInputs
    ) -> _ViewOutputs where SelectionValue: Hashable {
        #if canImport(Darwin)
        // TODO: Requires NavigationLink and picker navigation content.
        _openSwiftUIUnimplementedFailure()
        #else
        let body = _GraphValue(Body(base: value.value))
        return Body<SelectionValue>.Value._makeView(view: body, inputs: inputs)
        #endif
    }

    public static func _makeViewList<SelectionValue>(
        value: _GraphValue<_PickerValue<Self, SelectionValue>>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs where SelectionValue: Hashable {
        #if canImport(Darwin)
        // TODO: Requires NavigationLink and picker navigation content.
        _openSwiftUIUnimplementedFailure()
        #else
        let body = _GraphValue(Body(base: value.value))
        return Body<SelectionValue>.Value._makeViewList(view: body, inputs: inputs)
        #endif
    }
}

@available(*, unavailable)
extension NavigationLinkPickerStyle: Sendable {}

#if !canImport(Darwin)
// MARK: - NavigationLinkPickerStyle.Body

extension NavigationLinkPickerStyle {
    /// A link that shows the selected option at its end, and pushes the options.
    private struct Body<SelectionValue>: Rule where SelectionValue: Hashable {
        @Attribute var base: _PickerValue<NavigationLinkPickerStyle, SelectionValue>

        var value: some View {
            let configuration = base.configuration
            return Group(subviews: configuration.content) { children in
                let index = configuration.selectedBoundIndices(children: children).first?.wrappedValue
                NavigationLink {
                    NavigationLinkPickerOptions(selection: configuration.multiSelection, children: children)
                } label: {
                    HStack {
                        configuration.label
                        Spacer(minLength: 8)
                        if let index, children.indices.contains(index) {
                            children[index].foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - NavigationLinkPickerOptions

/// The pushed list of options, the selected one checked. Choosing one goes back.
private struct NavigationLinkPickerOptions<SelectionValue>: View where SelectionValue: Hashable {
    @Environment(\.dismiss)
    private var dismiss

    var selection: [Binding<SelectionValue>]
    var children: SubviewsCollection

    var body: some View {
        List {
            PickerContentView(
                selection: selection.map { binding in
                    Binding(
                        get: { binding.wrappedValue },
                        set: { value in
                            binding.wrappedValue = value
                            dismiss()
                        }
                    )
                },
                items: children
            )
            .toggleStyle(CheckmarkToggleStyle())
        }
    }
}
#endif
