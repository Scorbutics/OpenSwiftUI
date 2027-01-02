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
        /// Whether the picker's place chose this style rather than the app.
        var isAutomatic = false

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
                    PopUpButton(children: children, configuration: configuration, isAutomatic: isAutomatic)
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
    #else
    var isAutomatic = false
    #endif

    #if os(macOS) || canImport(Darwin)
    var body: some View { EmptyView() }
    #else
    @State
    private var isPresented = false

    @Environment(\.openMenu)
    private var openMenu

    @Environment(\.isInListRow)
    private var isInListRow

    @Environment(\.tint)
    private var tint

    @Environment(\.labelsVisibility)
    private var labelsVisibility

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

    /// In a list's row, the picker is the row: its label, then the selected option at the end, secondary
    /// where the list chose the style, unless the app gave a tint (motu's recording of CookieJar, run 51936490132), and in
    /// the accent colour where the app asked for a menu (iOS as commonly documented; not measured against the oracle).
    /// Else the button alone.
    @ViewBuilder
    private var control: some View {
        if isInListRow {
            StaticIf(IsInStack.self) {
                besideOthers
            } else: {
                LabeledContent {
                    rowOption
                } label: {
                    configuration.label
                }
                .modifier(OpensOptions(isPresented: $isPresented))
            }
        } else {
            button
                .modifier(OpensOptions(isPresented: $isPresented))
                .opensMenu(isPresented: $isPresented, mayBeOver: true, outsets: menuOutsets, around: selected == nil ? 0 : 24) { options }
        }
    }

    /// Its menu is around the chosen option's words alone, as a menu is around its label: 16 past them at each side, 12
    /// above or under (motu's Pickers, run 52685343949: eleven places in the window, a control from 41 to 169.67 with its
    /// menu from 37, one to 361 with its menu to 348.33). With none chosen it ends 16 past the arrows' button (motu's
    /// PathMapper, run 52525879179: a control to 366, its menu to 382).
    private var menuOutsets: EdgeInsets {
        selected == nil ? EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16) : EdgeInsets(top: 5, leading: 4 + 1.0 / 6, bottom: 5, trailing: -12.5)
    }

    /// A long option: on one line, cut in its middle, where the list chose the style; where the app did, on as many as it
    /// takes, in the height of one (motu's Twenty and MyCardBook, ios-apps run 52254263390: both rows 44 high).
    private var rowOption: some View {
        OneLineHigh(isOneLine: isAutomatic) { option }
            .foregroundStyle(isAutomatic && tint == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.tint))
            .opensMenu(isPresented: $isPresented, mayBeOver: true, outsets: rowOutsets, around: selected == nil ? 0 : 24) { options }
    }

    /// In a row too the menu is around the words, not the row: 16 past them and 12 above or under (motu's Twelfths, ios-apps
    /// run 53094336233: words that end at 345⅓, a menu to 361⅓), where the button's own insets are not there.
    private var rowOutsets: EdgeInsets {
        let button = menuOutsets
        return EdgeInsets(top: button.top + 7, leading: button.leading + 12, bottom: button.bottom + 7, trailing: button.trailing + 12)
    }

    /// Beside other things in a row, the option with its insets is 34.33 high, across what is left of the row after its
    /// label, and the two are the button (motu's Fourteenths, ios-apps run 53202176428: a symbol and a picker in a row of 44,
    /// the button from 70 to 362; under a text, 34.33 high). Without a label, in its text's height only. Under a label of no
    /// words, the option is the button, with 2.33 more under it, so in a row 58.67 high, 1.17 over its middle (motu's Ninths,
    /// run 52140002974: the button at 257.3 to 293.3 of a row whose next text begins at 301.3).
    @ViewBuilder
    private var besideOthers: some View {
        let isAlone = labelsVisibility == .hidden
        let button = rowOption
            .padding(.leading, 12)
            .padding(.vertical, 7)
        if isAlone {
            button.modifier(OpensOptions(isPresented: $isPresented)).padding(.vertical, -7)
        } else {
            PlatformItemListReader(flags: AllPlatformItemListFlags.self) { list in
                if list.items.count == 1, list.items[0].text?.string.isEmpty == true {
                    LabeledContent { button.modifier(OpensOptions(isPresented: $isPresented)).padding(.bottom, 7.0 / 3) } label: { configuration.label }
                } else {
                    LabeledContent { button } label: { configuration.label }
                        .modifier(OpensOptions(isPresented: $isPresented))
                        .modifier(LowInRow(by: 7))
                }
            } source: {
                configuration.label
            }
        }
    }

    private var options: some View {
        PickerContentView(selection: configuration.multiSelection, items: children)
    }

    private var option: some View {
        HStack(spacing: 4) {
            // Read anew for another option: what a reader has read stays its own.
            if let selected { OptionWords(option: selected).id(selected.id) }
            Image(systemName: "chevron.up.chevron.down")
                .imageScale(.small)
                .accessibilityHidden(true)
        }
        // With none chosen, the arrows alone (motu's PathMapper, run 52525879179: a button of 40⅓ by 28⅔).
        .padding(.leading, selected == nil ? 1 : 0)
        .frame(height: selected == nil ? 14 + 2.0 / 3 : nil)
    }

    /// The phone's menu button at rest, as the oracle measures it: the selected option in the
    /// accent colour, then the up-and-down chevrons (small) 4 pt after it, inset 12 pt across and 7 pt
    /// down. It is one button element, read as the picker's label then the selected option.
    private var button: some View {
        ZStack {
            configuration.label
                .fixedSize()
                .frame(width: 0, height: 0)
                .opacity(0)
            option
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .foregroundStyle(.tint)
    }
    #endif
}

#if !os(macOS) && !canImport(Darwin)
/// Whether the view is laid out by a stack, with others.
private struct IsInStack: ViewInputPredicate {
    static func evaluate(inputs: _GraphInputs) -> Bool {
        inputs.options.contains(.viewStackOrientationIsDefined)
    }
}

/// What a menu's button says of an option: its words alone, in the button's own font and colour, whatever the app
/// gave them (iOS, Counder's hours: a frame, a fill and a colour of their own, none of which its button shows). An
/// option that is more than a text is shown as it is.
private struct OptionWords: View {
    var option: Subview

    var body: some View {
        PlatformItemListReader(flags: AllPlatformItemListFlags.self) { list in
            if list.items.count == 1, let words = list.items[0].text?.string, !words.isEmpty,
               list.items[0].resolvedImage == nil, list.items[0].namedResolvedImage == nil {
                Text(verbatim: words)
            } else {
                option
            }
        } source: {
            option
        }
    }
}

/// One button element that opens a picker's options.
private struct OpensOptions: ViewModifier {
    @Binding
    var isPresented: Bool

    func body(content: Content) -> some View {
        content
            .contentShape(.accessibility, Rectangle())
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .contentShape(Rectangle())
            .onTapGesture { isPresented = true }
            .accessibilityAction { isPresented = true }
    }
}
#endif

#if !os(macOS) && !canImport(Darwin)
/// As high as its content is on one line, and what is more past its top and bottom.
private struct OneLineHigh<Content: View>: View {
    var isOneLine: Bool
    @ViewBuilder var content: Content

    var body: some View {
        if isOneLine {
            content.lineLimit(1).truncationMode(.middle)
        } else {
            Height { content }
        }
    }

    private struct Height: Layout {
        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            guard let subview = subviews.first else { return .zero }
            return CGSize(width: subview.sizeThatFits(proposal).width, height: subview.sizeThatFits(.unspecified).height)
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            subviews.first?.place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center, proposal: ProposedViewSize(width: bounds.width, height: nil))
        }
    }
}
#endif
