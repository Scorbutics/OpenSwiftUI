//
//  DisclosureGroup.swift
//  OpenSwiftUI
//
//  Written from the public interface and documentation of SwiftUI (MIT).
//

@_spi(Headless) public import OpenSwiftUICore

// MARK: - DisclosureGroup

/// A view that shows or hides another content view, based on the state of a disclosure control.
@available(OpenSwiftUI_v2_0, *)
@available(tvOS, unavailable)
@available(watchOS, unavailable)
public struct DisclosureGroup<Label, Content>: View where Label: View, Content: View {
    var label: Label
    var content: () -> Content
    var expansion: Binding<Bool>?
    @State private var isExpanded = false

    /// Creates a disclosure group with the given label and content views.
    public init(@ViewBuilder content: @escaping () -> Content, @ViewBuilder label: () -> Label) {
        self.label = label()
        self.content = content
    }

    /// Creates a disclosure group with the given label and content views, and a binding to the expansion state.
    public init(isExpanded: Binding<Bool>, @ViewBuilder content: @escaping () -> Content, @ViewBuilder label: () -> Label) {
        self.label = label()
        self.content = content
        expansion = isExpanded
    }

    public var body: some View {
        ResolvedDisclosureGroupStyle(configuration: DisclosureGroupStyleConfiguration(
            label: .init(), content: .init(), isExpanded: expansion ?? $isExpanded
        ))
        .viewAlias(DisclosureGroupStyleConfiguration.Label.self) { label }
        .viewAlias(DisclosureGroupStyleConfiguration.Content.self) { content() }
    }
}

@available(*, unavailable)
extension DisclosureGroup: Sendable {}

@available(OpenSwiftUI_v2_0, *)
@available(tvOS, unavailable)
@available(watchOS, unavailable)
extension DisclosureGroup where Label == Text {
    /// Creates a disclosure group, using a provided localized string key to create a text view for the label.
    nonisolated public init(_ titleKey: LocalizedStringKey, @ViewBuilder content: @escaping () -> Content) {
        self.init(content: content) { Text(titleKey) }
    }

    /// Creates a disclosure group, with a binding to the expansion state.
    nonisolated public init(_ titleKey: LocalizedStringKey, isExpanded: Binding<Bool>, @ViewBuilder content: @escaping () -> Content) {
        self.init(isExpanded: isExpanded, content: content) { Text(titleKey) }
    }

    /// Creates a disclosure group, using a provided string to create a text view for the label.
    @_disfavoredOverload
    nonisolated public init<S>(_ label: S, @ViewBuilder content: @escaping () -> Content) where S: StringProtocol {
        self.init(content: content) { Text(label) }
    }

    /// Creates a disclosure group, with a binding to the expansion state.
    @_disfavoredOverload
    nonisolated public init<S>(_ label: S, isExpanded: Binding<Bool>, @ViewBuilder content: @escaping () -> Content) where S: StringProtocol {
        self.init(isExpanded: isExpanded, content: content) { Text(label) }
    }
}

// MARK: - DisclosureGroupStyle

/// A type that specifies the appearance and interaction of disclosure groups within a view hierarchy.
@available(OpenSwiftUI_v4_0, *)
@available(tvOS, unavailable)
@available(watchOS, unavailable)
@preconcurrency
@MainActor
public protocol DisclosureGroupStyle {
    /// A view that represents the body of a disclosure group.
    associatedtype Body: View

    /// Creates a view that represents the body of a disclosure group.
    @ViewBuilder
    func makeBody(configuration: Configuration) -> Body

    /// The properties of a disclosure group instance being created.
    typealias Configuration = DisclosureGroupStyleConfiguration
}

/// The properties of a disclosure group instance.
@available(OpenSwiftUI_v4_0, *)
@available(tvOS, unavailable)
@available(watchOS, unavailable)
public struct DisclosureGroupStyleConfiguration {
    /// A type-erased label of a disclosure group.
    @MainActor
    @preconcurrency
    public struct Label: ViewAlias {
        nonisolated init() {}
    }

    /// A type-erased content of a disclosure group.
    @MainActor
    @preconcurrency
    public struct Content: ViewAlias {
        nonisolated init() {}
    }

    /// The label for the disclosure group.
    public let label: Label

    /// The content of the disclosure group.
    public let content: Content

    /// A binding to a Boolean that indicates whether the disclosure group is expanded.
    @Binding public var isExpanded: Bool

    init(label: Label, content: Content, isExpanded: Binding<Bool>) {
        self.label = label
        self.content = content
        _isExpanded = isExpanded
    }
}

@available(*, unavailable)
extension DisclosureGroupStyleConfiguration: Sendable {}

@available(*, unavailable)
extension DisclosureGroupStyleConfiguration.Label: Sendable {}

@available(*, unavailable)
extension DisclosureGroupStyleConfiguration.Content: Sendable {}

@available(OpenSwiftUI_v4_0, *)
@available(tvOS, unavailable)
@available(watchOS, unavailable)
extension View {
    /// Sets the style for disclosure groups within this view.
    nonisolated public func disclosureGroupStyle<S>(_ style: S) -> some View where S: DisclosureGroupStyle {
        modifier(DisclosureGroupStyleModifier(style: style))
    }
}

struct ResolvedDisclosureGroupStyle: StyleableView {
    var configuration: DisclosureGroupStyleConfiguration

    static var defaultStyleModifier: DisclosureGroupStyleModifier<AutomaticDisclosureGroupStyle> {
        DisclosureGroupStyleModifier(style: AutomaticDisclosureGroupStyle())
    }
}

struct DisclosureGroupStyleModifier<Style>: StyleModifier where Style: DisclosureGroupStyle {
    var style: Style

    func styleBody(configuration: DisclosureGroupStyleConfiguration) -> Style.Body {
        style.makeBody(configuration: configuration)
    }
}

// MARK: - AutomaticDisclosureGroupStyle

@available(OpenSwiftUI_v4_0, *)
@available(tvOS, unavailable)
@available(watchOS, unavailable)
extension DisclosureGroupStyle where Self == AutomaticDisclosureGroupStyle {
    /// A disclosure group style that resolves its appearance automatically based on the current context.
    @MainActor
    @preconcurrency
    public static var automatic: AutomaticDisclosureGroupStyle { .init() }
}

/// A disclosure group style that resolves its appearance automatically based on the current context.
@available(OpenSwiftUI_v4_0, *)
@available(tvOS, unavailable)
@available(watchOS, unavailable)
@MainActor
@preconcurrency
public struct AutomaticDisclosureGroupStyle: DisclosureGroupStyle {
    /// Creates an automatic disclosure group style.
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        DisclosureGroupBody(configuration: configuration)
    }
}

@available(*, unavailable)
extension AutomaticDisclosureGroupStyle: Sendable {}

/// A label that opens and closes its content, a chevron at its end: under it on a page; in a list, rows of the list's,
/// further in. As motu's recording of its Groups app has it (iPhone, iOS 18.5): on a page the label has 4 points above
/// and below and the button's tint, with the content right under it, spaced as any stack's; in a list the label is as a
/// row's text, only the chevron and an icon in the tint, and each level of content begins 20 further in.
private struct DisclosureGroupBody: View {
    let configuration: DisclosureGroupStyleConfiguration

    @Environment(\.isInListRow)
    private var isInList

    private static let indentation: CGFloat = 20
    private static let labelPadding: CGFloat = 4

    var body: some View {
        if isInList {
            header.buttonStyle(PlainButtonStyle())
            if configuration.isExpanded { configuration.content.padding(.leading, Self.indentation) }
        } else {
            VStack(alignment: .center, spacing: 0) {
                header
                if configuration.isExpanded { VStack { configuration.content } }
            }
        }
    }

    private var header: some View {
        Button {
            withAnimation { configuration.isExpanded.toggle() }
        } label: {
            HStack {
                configuration.label
                Spacer()
                Image(systemName: "chevron.forward")
                    .font(.system(size: 13, weight: .semibold))
                    .rotationEffect(.degrees(configuration.isExpanded ? 90 : 0))
                    // (iOS 26: black, Exporter and barcode-stash, ios-apps-26 run 53273717246.)
                    .foregroundStyle(_HeadlessLook.isGlass ? AnyShapeStyle(.primary) : AnyShapeStyle(.tint))
                    .accessibilityHidden(true)
            }
            .padding(.vertical, isInList ? 0 : Self.labelPadding)
            .contentShape(Rectangle())
        }
    }
}

// MARK: - OutlineGroup

/// A structure that computes views and disclosure groups on demand from an underlying collection of tree-structured,
/// identified data.
@available(OpenSwiftUI_v2_0, *)
@available(tvOS, unavailable)
@available(watchOS, unavailable)
public struct OutlineGroup<Data, ID, Parent, Leaf, Subgroup> where Data: RandomAccessCollection, ID: Hashable {
    var roots: [Data.Element]
    var id: KeyPath<Data.Element, ID>
    var children: KeyPath<Data.Element, Data?>
    var leaf: (Data.Element) -> Leaf
}

@available(*, unavailable)
extension OutlineGroup: Sendable {}

@available(OpenSwiftUI_v2_0, *)
@available(tvOS, unavailable)
@available(watchOS, unavailable)
extension OutlineGroup where ID == Data.Element.ID, Parent: View, Parent == Leaf, Subgroup == DisclosureGroup<Parent, OutlineSubgroupChildren>, Data.Element: Identifiable {
    /// Creates an outline group from a root data element and a key path to its children.
    public init<DataElement>(_ root: DataElement, children: KeyPath<DataElement, Data?>, @ViewBuilder content: @escaping (DataElement) -> Leaf) where ID == DataElement.ID, DataElement: Identifiable, DataElement == Data.Element {
        self.init(roots: [root], id: \.id, children: children, leaf: content)
    }

    /// Creates an outline group from a collection of root data elements and a key path to its children.
    public init<DataElement>(_ data: Data, children: KeyPath<DataElement, Data?>, @ViewBuilder content: @escaping (DataElement) -> Leaf) where ID == DataElement.ID, DataElement: Identifiable, DataElement == Data.Element {
        self.init(roots: Array(data), id: \.id, children: children, leaf: content)
    }
}

@available(OpenSwiftUI_v2_0, *)
@available(tvOS, unavailable)
@available(watchOS, unavailable)
extension OutlineGroup where Parent: View, Parent == Leaf, Subgroup == DisclosureGroup<Parent, OutlineSubgroupChildren> {
    /// Creates an outline group from a root data element, the key path to its identifier, and a key path to its children.
    public init<DataElement>(_ root: DataElement, id: KeyPath<DataElement, ID>, children: KeyPath<DataElement, Data?>, @ViewBuilder content: @escaping (DataElement) -> Leaf) where DataElement == Data.Element {
        self.init(roots: [root], id: id, children: children, leaf: content)
    }

    /// Creates an outline group from a collection of root data elements, the key path to their identifiers, and a key path to their children.
    public init<DataElement>(_ data: Data, id: KeyPath<DataElement, ID>, children: KeyPath<DataElement, Data?>, @ViewBuilder content: @escaping (DataElement) -> Leaf) where DataElement == Data.Element {
        self.init(roots: Array(data), id: id, children: children, leaf: content)
    }
}

@available(OpenSwiftUI_v2_0, *)
@available(tvOS, unavailable)
@available(watchOS, unavailable)
extension OutlineGroup: View where Parent: View, Leaf: View, Subgroup: View {
    @MainActor
    @preconcurrency
    public var body: some View {
        ForEach(roots, id: id) { element in
            if let below = element[keyPath: children] {
                DisclosureGroup {
                    OutlineSubgroupChildren(content: AnyView(Self(roots: Array(below), id: id, children: children, leaf: leaf)))
                } label: {
                    leaf(element)
                }
            } else {
                leaf(element)
            }
        }
    }
}

/// A type-erased view representing the children in an outline subgroup.
@available(OpenSwiftUI_v2_0, *)
@available(tvOS, unavailable)
@available(watchOS, unavailable)
public struct OutlineSubgroupChildren: View {
    var content: AnyView

    public var body: some View { content }
}

@available(*, unavailable)
extension OutlineSubgroupChildren: Sendable {}

@available(OpenSwiftUI_v2_0, *)
@available(tvOS, unavailable)
@available(watchOS, unavailable)
extension List where SelectionValue == Never {
    /// Creates a hierarchical list that computes its rows on demand from an underlying collection of identifiable data.
    public init<Data, RowContent>(_ data: Data, children: KeyPath<Data.Element, Data?>, @ViewBuilder rowContent: @escaping (Data.Element) -> RowContent) where Content == OutlineGroup<Data, Data.Element.ID, RowContent, RowContent, DisclosureGroup<RowContent, OutlineSubgroupChildren>>, Data: RandomAccessCollection, RowContent: View, Data.Element: Identifiable {
        self.init(selection: .none, content: OutlineGroup(data, children: children, content: rowContent))
    }

    /// Creates a hierarchical list that identifies its rows based on a key path to the identifier of the underlying data.
    public init<Data, ID, RowContent>(_ data: Data, id: KeyPath<Data.Element, ID>, children: KeyPath<Data.Element, Data?>, @ViewBuilder rowContent: @escaping (Data.Element) -> RowContent) where Content == OutlineGroup<Data, ID, RowContent, RowContent, DisclosureGroup<RowContent, OutlineSubgroupChildren>>, Data: RandomAccessCollection, ID: Hashable, RowContent: View {
        self.init(selection: .none, content: OutlineGroup(data, id: id, children: children, content: rowContent))
    }
}

@available(OpenSwiftUI_v2_0, *)
@available(tvOS, unavailable)
@available(watchOS, unavailable)
extension List {
    /// Creates a hierarchical list, optionally allowing users to select a single row.
    public init<Data, RowContent>(_ data: Data, children: KeyPath<Data.Element, Data?>, selection: Binding<SelectionValue?>?, @ViewBuilder rowContent: @escaping (Data.Element) -> RowContent) where Content == OutlineGroup<Data, Data.Element.ID, RowContent, RowContent, DisclosureGroup<RowContent, OutlineSubgroupChildren>>, Data: RandomAccessCollection, RowContent: View, Data.Element: Identifiable {
        self.init(selection: .single(selection), content: OutlineGroup(data, children: children, content: rowContent))
    }

    /// Creates a hierarchical list, optionally allowing users to select multiple rows.
    public init<Data, RowContent>(_ data: Data, children: KeyPath<Data.Element, Data?>, selection: Binding<Set<SelectionValue>>?, @ViewBuilder rowContent: @escaping (Data.Element) -> RowContent) where Content == OutlineGroup<Data, Data.Element.ID, RowContent, RowContent, DisclosureGroup<RowContent, OutlineSubgroupChildren>>, Data: RandomAccessCollection, RowContent: View, Data.Element: Identifiable {
        self.init(selection: .multiple(selection), content: OutlineGroup(data, children: children, content: rowContent))
    }
}
