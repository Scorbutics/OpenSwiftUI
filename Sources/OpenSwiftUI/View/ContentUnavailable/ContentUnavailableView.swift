//
//  ContentUnavailableView.swift
//  OpenSwiftUI
//
//  Status: WIP. As an iPhone lays it out (motu oracle, ApiCases `ContentUnavailableView.*`,
//  capture 50331892333): as wide and as tall as it is offered, its content in the middle,
//  19⅓ points in from its edges. The label's icon at 48 points over its title (title 2, bold),
//  12 apart (an image that does not exist still leaves the 12), the icon drawn 3 above where that
//  puts it; with actions, a label 3 further down (LabProbes.ContentUnavailableProbe, capture
//  50403137419). Label, description and actions 3 apart, the description (subheadline) keeping
//  17 under it, so actions (subheadline: "Retry" is 18⅓ tall) come 20 under a description and 3
//  under a title alone. Icon and description in the secondary colour, everything centred. The
//  label is one element, read by its title; the description and each action are their own.

@_spi(Headless) public import OpenSwiftUICore

// MARK: - ContentUnavailableView

/// An interface, consisting of a label and additional content, that you
/// display when the content of your app is unavailable to users.
@available(OpenSwiftUI_v5_0, *)
public struct ContentUnavailableView<Label, Description, Actions>: View where Label: View, Description: View, Actions: View {
    var label: Label
    var description: Description
    var actions: Actions

    static var padding: CGFloat { 19 + 1.0 / 3 }

    static var iconSize: CGFloat { 48 }

    static var iconSpacing: CGFloat { 12 }

    /// Whether the view has actions to show: the search's are none.
    static var hasActions: Bool {
        Actions.self != EmptyView.self && Actions.self != SearchUnavailableContent.Actions.self
    }

    static var sectionSpacing: CGFloat { 3 }

    static var descriptionTrailingSpace: CGFloat { 17 }

    static var iconLift: CGFloat { 3 }

    static var actionsLabelInset: CGFloat { 3 }

    /// Creates an interface, consisting of a label and additional content,
    /// that you display when the content of your app is unavailable to users.
    public init(
        @ViewBuilder label: () -> Label,
        @ViewBuilder description: () -> Description = { EmptyView() },
        @ViewBuilder actions: () -> Actions = { EmptyView() }
    ) {
        self.label = label()
        self.description = description()
        self.actions = actions()
    }

    public var body: some View {
        VStack(spacing: Self.sectionSpacing) {
            label
                .labelStyle(ContentUnavailableLabelStyle(hasActions: Self.hasActions))
                .font(.title2.bold())
                .accessibilityElement(children: .combine)
            description
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding(.bottom, Self.descriptionTrailingSpace)
            if Self.hasActions {
                // (iOS 26: 20 apart, MetriBar, ios-apps-26 run 53273717246.)
                VStack(spacing: _HeadlessLook.pick(nil, glass: 20)) {
                    actions
                }
                .font(.subheadline)
                // motu's recordings of cronica and github-contributions, run 51463261083: a bordered button is
                // 10 and 5 around its label, a capsule.
                .controlSize(.small)
            }
        }
        .multilineTextAlignment(.center)
        .padding(.vertical, Self.padding)
        .modifier(ContentUnavailableMargins(narrow: Self.padding))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

@available(*, unavailable)
extension ContentUnavailableView: Sendable {}

/// Its margins across: the wider ones on a phone's whole width, where a description of 343 points takes two lines and one
/// of 291 does not (motu's Twenty, ios-apps run 52254263390: between 30 and 44 each side of 402, not known closer).
private struct ContentUnavailableMargins: ViewModifier, Layout {
    var narrow: CGFloat
    /// (iOS 26: a line 335 wide in 402, and none of 353: SqwizzeyFlow and MetriBar, ios-apps-26 run 53273717246.)
    static var wide: CGFloat { _HeadlessLook.pick(36, glass: 32) }

    func body(content: Content) -> some View { self { content } }

    private func margin(_ width: CGFloat?) -> CGFloat { (width ?? 0) >= 400 ? Self.wide : narrow }

    private func inner(_ proposal: ProposedViewSize) -> ProposedViewSize {
        let margin = margin(proposal.width)
        return ProposedViewSize(width: proposal.width.map { max(0, $0 - 2 * margin) }, height: proposal.height)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let size = subviews.first?.sizeThatFits(inner(proposal)) ?? .zero
        return CGSize(width: size.width + 2 * margin(proposal.width), height: size.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center, proposal: inner(proposal))
    }
}

/// The label of a content-unavailable view: its icon at 48 points over its title.
private struct ContentUnavailableLabelStyle: LabelStyle {
    var hasActions: Bool

    typealias Metrics = ContentUnavailableView<EmptyView, EmptyView, EmptyView>

    func makeBody(configuration: Configuration) -> some View {
        VStack(spacing: Metrics.iconSpacing) {
            configuration.icon
                .font(.system(size: Metrics.iconSize))
                .foregroundStyle(.secondary)
                .offset(y: -Metrics.iconLift)
                .accessibilityHidden(true)
            configuration.title
                .font(.title2.bold())
        }
        .padding(.top, hasActions ? Metrics.actionsLabelInset : 0)
    }
}

@available(OpenSwiftUI_v5_0, *)
extension ContentUnavailableView where Label == OpenSwiftUI.Label<Text, Image>, Description == Text?, Actions == EmptyView {
    /// Creates an interface, consisting of a title generated from a localized
    /// string, an image and additional content, that you display when the
    /// content of your app is unavailable to users.
    nonisolated public init(_ title: LocalizedStringKey, image name: String, description: Text? = nil) {
        self.init(label: { OpenSwiftUI.Label(title, image: name) }, description: { description })
    }

    /// Creates an interface, consisting of a title generated from a localized
    /// string, a system icon image and additional content, that you display
    /// when the content of your app is unavailable to users.
    nonisolated public init(_ title: LocalizedStringKey, systemImage name: String, description: Text? = nil) {
        self.init(label: { OpenSwiftUI.Label(title, systemImage: name) }, description: { description })
    }

    /// Creates an interface, consisting of a title generated from a string,
    /// an image and additional content, that you display when the content of
    /// your app is unavailable to users.
    @_disfavoredOverload
    nonisolated public init<S>(_ title: S, image name: String, description: Text? = nil) where S: StringProtocol {
        self.init(label: { OpenSwiftUI.Label(title, image: name) }, description: { description })
    }

    /// Creates an interface, consisting of a title generated from a string,
    /// a system icon image and additional content, that you display when the
    /// content of your app is unavailable to users.
    @_disfavoredOverload
    nonisolated public init<S>(_ title: S, systemImage name: String, description: Text? = nil) where S: StringProtocol {
        self.init(label: { OpenSwiftUI.Label(title, systemImage: name) }, description: { description })
    }
}

@available(OpenSwiftUI_v5_0, *)
extension ContentUnavailableView where Label == SearchUnavailableContent.Label, Description == SearchUnavailableContent.Description, Actions == SearchUnavailableContent.Actions {
    /// Creates a `ContentUnavailableView` instance that conveys a search state.
    public static var search: ContentUnavailableView<SearchUnavailableContent.Label, SearchUnavailableContent.Description, SearchUnavailableContent.Actions> {
        ContentUnavailableView(
            label: { SearchUnavailableContent.Label(text: nil) },
            description: { SearchUnavailableContent.Description() },
            actions: { SearchUnavailableContent.Actions() }
        )
    }

    /// Creates a `ContentUnavailableView` instance that conveys a search state.
    public static func search(text: String) -> ContentUnavailableView<Label, Description, Actions> {
        ContentUnavailableView(
            label: { SearchUnavailableContent.Label(text: text) },
            description: { SearchUnavailableContent.Description() },
            actions: { SearchUnavailableContent.Actions() }
        )
    }
}

// MARK: - SearchUnavailableContent

/// A view that represents the content of a search that returned no results.
@available(OpenSwiftUI_v5_0, *)
public struct SearchUnavailableContent {
    /// A view that represents the label of a search that returned no results.
    @MainActor
    @preconcurrency
    public struct Label: View {
        var text: String?

        public var body: some View {
            OpenSwiftUI.Label {
                if let text {
                    Text("No Results for \u{201C}\(text)\u{201D}")
                } else {
                    Text("No Results")
                }
            } icon: {
                Image(systemName: "magnifyingglass")
            }
        }
    }

    /// A view that represents the description of a search that returned no results.
    @MainActor
    @preconcurrency
    public struct Description: View {
        public var body: some View {
            Text("Check the spelling or try a new search.")
        }
    }

    /// A view that represents the actions of a search that returned no results: none.
    @MainActor
    @preconcurrency
    public struct Actions: View {
        public var body: some View {
            EmptyView()
        }
    }
}

@available(*, unavailable)
extension SearchUnavailableContent: Sendable {}

@available(*, unavailable)
extension SearchUnavailableContent.Label: Sendable {}

@available(*, unavailable)
extension SearchUnavailableContent.Description: Sendable {}

@available(*, unavailable)
extension SearchUnavailableContent.Actions: Sendable {}
