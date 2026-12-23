//
//  MenuPickerStyle.swift
//  OpenSwiftUI
//
//  Audited for 6.5.4
//  Status: Complete
//  ID: 3B107758489FA4A296571EA067C9AECB (SwiftUI)

import OpenAttributeGraphShims
@_spi(ForOpenSwiftUIOnly)
public import OpenSwiftUICore

// MARK: - PickerStyle + Menu

@available(OpenSwiftUI_v2_0, *)
@available(OpenSwiftUI_tvOS_v5_0, *)
@available(watchOS, unavailable)
extension PickerStyle where Self == MenuPickerStyle {
    /// A picker style that presents the options as a menu when the user presses a
    /// button, or as a submenu when nested within a larger menu.
    ///
    /// Use this style when there are more than five options. Consider using
    /// ``PickerStyle/inline`` when there are fewer than five options.
    ///
    /// The button itself indicates the selected option. You can include additional
    /// controls in the set of options, such as a button to customize the list of
    /// options.
    ///
    /// To apply this style to a picker, or to a view that contains pickers, use the
    /// ``View/pickerStyle(_:)`` modifier.
    @_alwaysEmitIntoClient
    public static var menu: MenuPickerStyle { .init() }
}

// MARK: - MenuPickerStyle

/// A picker style that presents the options as a menu when the user presses a
/// button, or as a submenu when nested within a larger menu.
///
/// You can also use ``PickerStyle/menu`` to construct this style.
@available(OpenSwiftUI_v2_0, *)
@available(OpenSwiftUI_tvOS_v5_0, *)
@available(watchOS, unavailable)
public struct MenuPickerStyle: PickerStyle {
    /// Creates a menu picker style.
    public init() {
        _openSwiftUIEmptyStub()
    }

    public static func _makeView<SelectionValue>(
        value: _GraphValue<_PickerValue<Self, SelectionValue>>,
        inputs: _ViewInputs
    ) -> _ViewOutputs where SelectionValue: Hashable {
        let configuration = value.value[offset: { .of(&$0.configuration) }]
        let body = _GraphValue(Body(configuration: configuration, isBordered: true))
        return Body<SelectionValue>.Value._makeView(view: body, inputs: inputs)
    }

    public static func _makeViewList<SelectionValue>(
        value: _GraphValue<_PickerValue<Self, SelectionValue>>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs where SelectionValue: Hashable {
        let configuration = value.value[offset: { .of(&$0.configuration) }]
        let body = _GraphValue(Body(configuration: configuration, isBordered: true))
        return Body<SelectionValue>.Value._makeViewList(view: body, inputs: inputs)
    }
}

@available(*, unavailable)
extension MenuPickerStyle: Sendable {}

// MARK: - BorderlessMenuPickerStyle

#if os(macOS)
@_spi(Private)
@available(OpenSwiftUI_v3_0, *)
@available(iOS, unavailable)
@available(tvOS, unavailable)
@available(watchOS, unavailable)
public struct BorderlessMenuPickerStyle: PickerStyle {
    public init() {
        _openSwiftUIEmptyStub()
    }

    public static func _makeView<SelectionValue>(
        value: _GraphValue<_PickerValue<Self, SelectionValue>>,
        inputs: _ViewInputs
    ) -> _ViewOutputs where SelectionValue: Hashable {
        let configuration = value.value[offset: { .of(&$0.configuration) }]
        let body = _GraphValue(MenuPickerStyle.Body(configuration: configuration, isBordered: false))
        return MenuPickerStyle.Body<SelectionValue>.Value._makeView(view: body, inputs: inputs)
    }

    public static func _makeViewList<SelectionValue>(
        value: _GraphValue<_PickerValue<Self, SelectionValue>>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs where SelectionValue: Hashable {
        let configuration = value.value[offset: { .of(&$0.configuration) }]
        let body = _GraphValue(MenuPickerStyle.Body(configuration: configuration, isBordered: false))
        return MenuPickerStyle.Body<SelectionValue>.Value._makeViewList(view: body, inputs: inputs)
    }
}

@_spi(Private)
@available(*, unavailable)
extension BorderlessMenuPickerStyle: Sendable {}
#endif

// MARK: - MenuPickerStyle.Body

extension MenuPickerStyle {
    // Construct subview groups in this module to avoid a generic copy failure with static linking in Swift 6.3.3.
    struct Body<SelectionValue>: Rule where SelectionValue: Hashable {
        @Attribute var configuration: PickerStyleConfiguration<SelectionValue>
        var isBordered: Bool

        var value: some View {
            StaticIf(in: .menu) {
                menu
            } else: {
                #if os(macOS)
                StaticIf(ButtonStylePredicate<AccessoryBarButtonStyle>.self) {
                    popUpButton(style: .accessoryBar)
                        .modifier(LabelsHiddenModifier().requiring(buttonStyle: .accessoryBar))
                } else: {
                    StaticIf(ButtonStylePredicate<AccessoryBarActionButtonStyle>.self) {
                        popUpButton(style: .accessoryBarAction)
                            .modifier(LabelsHiddenModifier().requiring(buttonStyle: .accessoryBarAction))
                    } else: {
                        StaticIf(StyleContextAcceptsPredicate<ToolbarStyleContext>.self) {
                            popUpButton(style: .textured)
                                .modifier(LabelsHiddenModifier().requiring(buttonStyle: .accessoryBar))
                                .platformItemChildren(
                                    systemItem: .menu,
                                    primaryAction: nil,
                                    menuIndicatorVisibility: .automatic,
                                    controlSize: .regular
                                ) {
                                    Group {
                                        GroupElementsOfContent(subviews: content) { children in
                                            PickerContentView(selection: configuration.multiSelection, items: children)
                                        }
                                    }
                                }
                        } else: {
                            popUpButton(style: .normal)
                        }
                    }
                }
                #else
                popUpButton
                #endif
            }
        }

        private var menu: some View {
            Group {
                GroupElementsOfContent(subviews: content) { children in
                    Menu {
                        PickerContentView(selection: configuration.multiSelection, items: children)
                    } label: {
                        configuration.label
                    }
                    .menuStyle(DefaultMenuStyle())
                }
            }
        }

        #if os(macOS)
        private func popUpButton(style: AppKitMenuConfiguration.Style) -> some View {
            _UnaryViewAdaptor {
                Group {
                    GroupElementsOfContent(subviews: content) { children in
                        PopUpButton(
                            children: children,
                            configuration: configuration,
                            menuButtonStyle: isBordered ? style : .borderless
                        )
                    }
                }
            }
        }
        #else
        private var popUpButton: some View {
            Group {
                GroupElementsOfContent(subviews: content) { children in
                    PopUpButton(children: children, configuration: configuration)
                }
            }
        }
        #endif

        private var content: some View {
            configuration.content
                .sectionStyle(MenuPickerOptionSectionStyle())
                .styleContext(.menu)
        }
    }
}

// MARK: - MenuPickerOptionSectionStyle

struct MenuPickerOptionSectionStyle: SectionStyle {
    func makeBody(configuration: Configuration) -> some View {
        #if os(macOS)
        Divider()._untagged()
        #endif
        configuration.header
            .platformItemSystemType(.section)
            ._untagged()
        configuration.content
        Divider()._untagged()
    }
}

// FIXME: - Temporary pop-up button control

struct PopUpButton<SelectionValue>: View where SelectionValue: Hashable {
    var children: SubviewsCollection
    var configuration: PickerStyleConfiguration<SelectionValue>
    #if os(macOS)
    var menuButtonStyle: AppKitMenuConfiguration.Style
    #endif

    #if os(macOS) || canImport(Darwin)
    var body: some View { EmptyView() }
    #else
    @State
    private var isPresented = false

    @Environment(\.openMenu)
    private var openMenu

    private var selected: Subview? {
        children.first { child in
            configuration.multiSelection.contains { child.base.traits.tag(for: SelectionValue.self) == $0.wrappedValue }
        }
    }

    var body: some View {
        if openMenu != nil {
            // In a menu, a menu of its options.
            HeadlessMenu(
                label: configuration.label,
                content: PickerContentView(selection: configuration.multiSelection, items: children),
                primaryAction: nil
            )
        } else {
            control
        }
    }

    /// The phone's menu button at rest, as the oracle measures it: the selected option in the
    /// accent colour, then the up-and-down chevrons (small) 4 pt after it, inset 12 pt across and 7 pt
    /// down. It is one button element, read as the picker's label then the selected option.
    private var control: some View {
        ZStack {
            configuration.label
                .fixedSize()
                .frame(width: 0, height: 0)
                .opacity(0)
            HStack(spacing: 4) {
                if let selected { selected }
                Image(systemName: "chevron.up.chevron.down")
                    .imageScale(.small)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .foregroundStyle(.tint)
        .contentShape(.accessibility, Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .contentShape(Rectangle())
        .onTapGesture { isPresented = true }
        .accessibilityAction { isPresented = true }
        .opensMenu(isPresented: $isPresented) {
            PickerContentView(selection: configuration.multiSelection, items: children)
        }
    }
    #endif
}
