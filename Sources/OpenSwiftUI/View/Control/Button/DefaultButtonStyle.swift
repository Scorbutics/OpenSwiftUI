//
//  DefaultButtonStyle.swift
//  OpenSwiftUI
//
//  Audited for 6.5.4
//  Status: Complete (Blocked by various of context)

public import OpenSwiftUICore

// MARK: - PrimitiveButtonStyle + DefaultButtonStyle

@available(OpenSwiftUI_v1_0, *)
extension PrimitiveButtonStyle where Self == DefaultButtonStyle {
    /// The default button style, based on the button's context.
    ///
    /// If you create a button directly on a blank canvas, the style varies by
    /// platform. iOS uses the borderless button style by default, whereas macOS,
    /// tvOS, and watchOS use the bordered button style.
    ///
    /// If you create a button inside a container, like a ``List``, the style
    /// resolves to the recommended style for buttons inside that container for
    /// that specific platform.
    ///
    /// You can override a button's style. To apply the default style to a
    /// button, or to a view that contains buttons, use the
    /// ``View/buttonStyle(_:)`` modifier.
    @_alwaysEmitIntoClient
    @MainActor
    @preconcurrency
    public static var automatic: DefaultButtonStyle {
        .init()
    }
}

// MARK: - DefaultButtonStyle

/// The default button style, based on the button's context.
///
/// You can also use ``PrimitiveButtonStyle/automatic`` to construct this style.
@available(OpenSwiftUI_v1_0, *)
public struct DefaultButtonStyle: PrimitiveButtonStyle {
    /// Creates a default button style.
    nonisolated public init() {
        _openSwiftUIEmptyStub()
    }

    public func makeBody(configuration: Configuration) -> some View {
        #if canImport(Darwin)
        Button(configuration)
            // TODO: iOS/visionOS DefaultListButtonStyle in GroupedFormStyleContext.
            // TODO: iOS/visionOS SidebarButtonStyle in SidebarListStyleContext.
            // TODO: DefaultListButtonStyle in AnyListStyleContext.
            .modifier(
                PrimitiveButtonStyleContainerModifier(style: BorderlessButtonStyle())
                    .requiring(TableStyleContext.self)
            )
            // TODO: BorderlessButtonStyle in TabSectionStyleContext.
            .modifier(
                PrimitiveButtonStyleContainerModifier(style: PlatformItemListButtonStyle())
                    .requiring(MenuStyleContext.self)
            )
            .modifier(
                PrimitiveButtonStyleContainerModifier(style: PlatformItemListButtonStyle())
                    .requiring(SwipeActionsStyleContext.self)
            )
            // TODO: iOS/visionOS ToolbarButtonStyle in ToolbarStyleContext.
            // TODO: SearchCompletionButtonStyle(kind: nil) in TextInputSuggestionsContext.
            // TODO: macOS ToolbarButtonStyle in ToolbarStyleContext.
            // TODO: macOS SheetToolbarButtonStyle in SheetToolbarStyleContext.
            // TODO: macOS ListAccessoryBarButtonStyle in ListAccessoryBarStyleContext.
            .modifier(
                PrimitiveButtonStyleContainerModifier(style: SidebarSectionActionButtonStyle())
                    .requiring(SidebarSectionActionStyleContext.self)
            )
            .modifier(
                PrimitiveButtonStyleContainerModifier(style: PlatformItemListButtonStyle())
                    .requiring(AccessibilityQuickActionStyleContext.self)
            )
            .modifier(
                ButtonStyleContainerModifier(style: AccessibilityButtonStyle())
                    .requiring(AccessibilityRepresentableStyleContext.self)
            )
            #if os(iOS) || os(visionOS)
            .modifier(StaticIf(
                idiom: .clarityUI,
                then: ButtonStyleContainerModifier(style: PlatterButtonStyle(isProminent: false)),
                else: EmptyModifier()
            ))
            #endif
            .buttonStyle(PlatformFallbackButtonStyle())
        #else
        // Off Darwin there is no platform control: the iPhone default, which is borderless.
        // One view, made where it is placed: a toolbar's item is in the bar's environment there only.
        _UnaryViewAdaptor(
            Button(role: configuration.role, action: configuration.trigger) {
                // Around the stack a label is, not each of its views: a spacer beside a text stays one (motu's Touchdown,
                // run 52525879179: "ADD TO CART" on one line).
                HStack { configuration.label }.modifier(NavigationBarButtonRoom()).modifier(GlassConfirm(isOn: configuration.role == .confirm))
            }
            .buttonStyle(PlatformFallbackButtonStyle())
            .modifier(NavigationBarButtonMargin())
        )
        #endif
    }
}

@available(*, unavailable)
extension DefaultButtonStyle: Sendable {}

// MARK: - PlatformFallbackButtonStyle

struct PlatformFallbackButtonStyle: PrimitiveButtonStyle {
    #if !canImport(Darwin)
    @Environment(\.isInListRow)
    private var isInListRow

    @Environment(\.isInListHeader)
    private var isInListHeader

    @Environment(\.listStyleKind)
    private var listStyle
    #endif

    func makeBody(configuration: Configuration) -> some View {
        #if canImport(Darwin)
        Button(configuration)
            .modifier(StaticIf(
                idiom: .widget,
                then: ButtonStyleContainerModifier(style: WidgetBorderedButtonStyle()),
                else: EmptyModifier()
            ))
            #if os(macOS)
            .buttonStyle(BorderedButtonStyle())
            #else
            .modifier(StaticIf(
                idiom: .carPlay,
                then: PrimitiveButtonStyleContainerModifier(
                    style: BorderedButtonStyle_CarMac(tint: nil, isProminent: false)
                ),
                else: EmptyModifier()
            ))
            .buttonStyle(ConditionallyBorderedStyle())
            #endif
        #else
        if isInListHeader, listStyle.isPlain {
            // In a plain list's header, a button as anywhere else: body type, the accent's colour (ProFlix's "See All",
            // run 51857508525).
            Button(configuration)
                .buttonStyle(BorderlessButtonStyle())
                .font(.body.inLabel)
                .preference(key: ListHeaderButtonKey.self, value: true)
        } else if isInListRow, listStyle.hasPlainButtons {
            // In a plain, inset or sidebar list's row, the text's colour (motu's ListStyleProbe, capture
            // 51113133664); in a grouped one, the accent's.
            Button(configuration)
                .buttonStyle(BorderlessButtonStyle())
                .tint(.primary)
                .environment(\.isRowsOwnButton, true)
                .modifier(TakesRow(trigger: configuration.trigger))
        } else if isInListRow {
            Button(configuration)
                .buttonStyle(BorderlessButtonStyle())
                .environment(\.isRowsOwnButton, true)
                .modifier(TakesRow(trigger: configuration.trigger))
        } else {
            Button(configuration)
                .buttonStyle(BorderlessButtonStyle())
        }
        #endif
    }
}

#if !canImport(Darwin)
private struct IsRowsOwnButtonKey: EnvironmentKey { static var defaultValue: Bool { false } }

extension EnvironmentValues {
    /// Whether a button is of the default style in a list's row.
    var isRowsOwnButton: Bool {
        get { self[IsRowsOwnButtonKey.self] }
        set { self[IsRowsOwnButtonKey.self] = newValue }
    }
}

/// In a list's row a button of the default style is the whole row's: a touch anywhere in it does what it does (as
/// commonly documented of SwiftUI, and why a row with two buttons gives them another style).
private struct TakesRow: ViewModifier {
    var trigger: () -> Void

    @Environment(\.isEnabled) private var isEnabled
    @State private var button = ListRowButton()

    func body(content: Content) -> some View {
        let _ = button.trigger = trigger
        content.preference(key: ListRowLinkKey.self, value: ListRowLink(buttons: isEnabled ? [button] : []))
    }
}
#endif

// MARK: - View + DefaultButtonStyle

@_spi(Private)
@available(OpenSwiftUI_v5_0, *)
extension View {
    nonisolated public func automaticButtonStyle(_ style: some ButtonStyle) -> some View {
        modifier(AutomaticStyleOverrideModifier(
            PlatformFallbackButtonStyle.self,
            modifier: ButtonStyleModifier(style: style)
        ))
    }

    nonisolated public func automaticButtonStyle(_ style: some PrimitiveButtonStyle) -> some View {
        modifier(AutomaticStyleOverrideModifier(
            PlatformFallbackButtonStyle.self,
            modifier: ButtonStyleModifier(style: style)
        ))
    }
}
