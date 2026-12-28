//
//  ControlGroup.swift
//  OpenSwiftUI
//
//  Written from the public interface and observed outputs (MIT).
//
//  Off a platform control the group is drawn as views: one platter, its
//  children side by side in equal segments with a divider between them, each
//  segment one button element.

@_spi(Headless) public import OpenSwiftUICore

// MARK: - ControlGroup

/// A container view that displays semantically-related controls
/// in a visually-appropriate manner for the context.
@available(OpenSwiftUI_v3_0, *)
@available(watchOS, unavailable)
public struct ControlGroup<Content>: View where Content: View {
    var content: Content
    var label: AnyView?

    @Environment(\.controlGroupStyle) private var style

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        if let style {
            style.makeBody(ControlGroupStyleConfiguration(
                content: .init(view: AnyView(content)),
                label: .init(view: label ?? AnyView(EmptyView()))
            ))
        } else {
            ControlGroupSegmentsView(content: content)
        }
    }
}

@available(OpenSwiftUI_v4_0, *)
@available(watchOS, unavailable)
extension ControlGroup where Content == ControlGroupStyleConfiguration.Content {
    /// Creates a control group based on a style configuration.
    public init(_ configuration: ControlGroupStyleConfiguration) {
        self.content = configuration.content
        self.label = AnyView(configuration.label)
    }
}

@available(*, unavailable)
extension ControlGroup: Sendable {}

@available(OpenSwiftUI_v4_0, *)
@available(watchOS, unavailable)
extension ControlGroup {
    /// Creates a new control group with the specified content and a label.
    public init<C, L>(
        @ViewBuilder content: () -> C,
        @ViewBuilder label: () -> L
    ) where Content == LabeledControlGroupContent<C, L>, C: View, L: View {
        let label = label()
        self.init { LabeledControlGroupContent(content: content(), label: label) }
        self.label = AnyView(label)
    }

    /// Creates a new control group with the specified content that generates
    /// its label from a localized string key.
    public init<C>(
        _ titleKey: LocalizedStringKey,
        @ViewBuilder content: () -> C
    ) where Content == LabeledControlGroupContent<C, Text>, C: View {
        self.init(content: content) { Text(titleKey) }
    }

    /// Creates a new control group with the specified content that generates
    /// its label from a string.
    @_disfavoredOverload
    public init<C, S>(
        _ title: S,
        @ViewBuilder content: () -> C
    ) where Content == LabeledControlGroupContent<C, Text>, C: View, S: StringProtocol {
        self.init(content: content) { Text(title) }
    }

    /// Creates a new control group with the specified content that generates
    /// its label from a localized string key and a system image.
    public init<C>(
        _ titleKey: LocalizedStringKey,
        systemImage: String,
        @ViewBuilder content: () -> C
    ) where Content == LabeledControlGroupContent<C, Label<Text, Image>>, C: View {
        self.init(content: content) { Label(titleKey, systemImage: systemImage) }
    }

    /// Creates a new control group with the specified content that generates
    /// its label from a string and a system image.
    @_disfavoredOverload
    public init<C, S>(
        _ title: S,
        systemImage: String,
        @ViewBuilder content: () -> C
    ) where Content == LabeledControlGroupContent<C, Label<Text, Image>>, C: View, S: StringProtocol {
        self.init(content: content) { Label(title, systemImage: systemImage) }
    }
}

// MARK: - LabeledControlGroupContent

/// A view that represents the body of a control group with a specified label.
/// Laid out inline, the group shows its content; the label is what a menu
/// presentation would name it by.
@available(OpenSwiftUI_v4_0, *)
@available(watchOS, unavailable)
public struct LabeledControlGroupContent<Content, Label>: View where Content: View, Label: View {
    var content: Content
    var label: Label

    public var body: some View {
        content
    }
}

@available(*, unavailable)
extension LabeledControlGroupContent: Sendable {}

// MARK: - ControlGroupSegments

/// The group as iOS lays it out inline: one platter of equal segments.
struct ControlGroupSegmentsView<Content>: View where Content: View {
    var content: Content

    var body: some View {
        _VariadicView.Tree(ControlGroupSegments()) {
            content
        }
    }
}

private struct ControlGroupSegments: _VariadicView.UnaryViewRoot {
    func body(children: _VariadicView.Children) -> some View {
        let last = children.last?.id
        HStack(spacing: 0) {
            ForEach(children) { child in
                child
                    .buttonStyle(.plain)
                    .font(.footnote)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isButton)
                if child.id != last {
                    Color(_light: Color(red: 214 / 255, green: 214 / 255, blue: 217 / 255), dark: Color(red: 74 / 255, green: 74 / 255, blue: 81 / 255))
                        .frame(width: 1, height: 18)
                        .accessibilityHidden(true)
                }
            }
        }
        .frame(height: 32)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color(_light: Color(red: 120 / 255, green: 120 / 255, blue: 128 / 255, opacity: 0.12), dark: Color(red: 120 / 255, green: 120 / 255, blue: 128 / 255, opacity: 0.24)))
        )
        .frame(height: 31, alignment: .top)
    }
}
