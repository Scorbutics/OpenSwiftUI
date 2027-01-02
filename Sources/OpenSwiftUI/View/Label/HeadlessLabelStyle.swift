//
//  HeadlessLabelStyle.swift
//  OpenSwiftUI
//
//  Status: Non-Darwin only. A label where no style is set: in a list's row, or anywhere else.

#if !canImport(Darwin)
@_spi(Headless) import OpenSwiftUICore

struct HeadlessLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        PlacedLabel(configuration: configuration)
    }
}

private struct PlacedLabel: View {
    var configuration: LabelStyleConfiguration

    @Environment(\.isInListRow)
    private var isInListRow

    /// (A section's header is made where its rows are: what is around it says that it is one.)
    @Environment(\.isInListHeader)
    private var isInListHeader

    @Environment(\.openMenu)
    private var openMenu

    var body: some View {
        if isInListRow, !isInListHeader, openMenu == nil {
            ListRowLabel(configuration: configuration)
        } else {
            Label(configuration).labelStyle(FallbackLabelStyle())
        }
    }
}

/// In a list's row the icon is large, in the tint, in the middle of a column 28 wide, and the title begins 16 after it,
/// where the row's line begins too (the oracle, motu's recording of RLLM, run 51589440962: rows of content at 40, their
/// icons' middles at 53 and 54.2, their titles at 84.3).
private struct ListRowLabel: View {
    var configuration: LabelStyleConfiguration

    @Environment(\.isEnabled)
    private var isEnabled

    @Environment(\.foregroundStyle)
    private var foregroundStyle

    /// The tint, or what the app draws the label in (motu's recording of CookieJar, run 51936490132).
    private var iconStyle: AnyShapeStyle { isEnabled || _HeadlessLook.isGlass ? foregroundStyle ?? AnyShapeStyle(.tint) : AnyShapeStyle(.gray) }

    private static let iconWidth: CGFloat = 28
    private static let spacing: CGFloat = 16

    var body: some View {
        HStack(alignment: ._firstTextLineCenter, spacing: Self.spacing) {
            configuration.icon
                .imageScale(.large)
                .foregroundStyle(iconStyle)
                .frame(width: Self.iconWidth)
                .modifier(LowInRow(by: 4))
            configuration.title
                .multilineTextAlignment(.leading)
                // Disabled, only the icon is dimmed (XiaoWaiStudio's settings, run 51857508525).
                .transformEnvironment(\.foregroundStyle) { if !isEnabled { $0 = AnyShapeStyle(.primary) } }
                .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
                // Beside a stack of texts the icon is in the middle of it, not of one of its lines (Shortcuts-Example-iOS14's
                // people, motu's ios-apps run 52749864338: rows of 58⅔, not of 63⅔).
                .alignmentGuide(._firstTextLineCenter) { d in
                    let line = d[VerticalAlignment._firstTextLineCenter]
                    return line > d[.firstTextBaseline] ? d[VerticalAlignment.center] : line
                }
        }
    }
}
#endif
