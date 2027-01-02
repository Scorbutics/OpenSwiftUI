//
//  NavigationLink.swift
//  OpenSwiftUI
//
//  Written from the public interface and documentation of SwiftUI (MIT), and the oracle's outputs
//  (motu, oracle/).
//  Status: WIP. A link at rest is a button showing its label (the oracle: an element with the button
//  trait, its label in the accent color). Activating it pushes its destination on the enclosing
//  stack, or appends its value to the stack's path, and a link in a list row is drawn as any button.
//

import OpenAttributeGraphShims
public import OpenSwiftUICore

// MARK: - NavigationLink

/// A view that controls a navigation presentation.
@available(OpenSwiftUI_v1_0, *)
@MainActor
@preconcurrency
public struct NavigationLink<Label, Destination>: View where Label: View, Destination: View {
    let label: Label
    let destination: Destination?
    /// A bound link's: true while its destination is pushed.
    let isActive: Binding<Bool>?
    /// A value link's: what it appends to the stack's path.
    let value: NavigationPath.Element?

    init(label: Label, destination: Destination?, isActive: Binding<Bool>? = nil, value: NavigationPath.Element? = nil) {
        self.value = value
        self.label = label
        self.destination = destination
        self.isActive = isActive
    }

    /// Creates a navigation link that presents the destination view.
    public init(destination: Destination, @ViewBuilder label: () -> Label) {
        self.init(label: label(), destination: destination)
    }

    /// Creates a navigation link that presents the destination view when active: setting
    /// `isActive` pushes or pops it, activating the link sets it, and popping the destination clears
    /// it. Active when it appears, its destination is shown pushed, without a slide.
    @available(*, deprecated, message: "use NavigationLink(value:label:), or navigationDestination(isPresented:destination:)")
    public init(destination: Destination, isActive: Binding<Bool>, @ViewBuilder label: () -> Label) {
        self.init(label: label(), destination: destination, isActive: isActive)
    }

    /// Creates a navigation link that presents the destination view when active.
    @available(*, deprecated, message: "use NavigationLink(value:label:), or navigationDestination(isPresented:destination:)")
    public init(isActive: Binding<Bool>, @ViewBuilder destination: () -> Destination, @ViewBuilder label: () -> Label) {
        self.init(label: label(), destination: destination(), isActive: isActive)
    }

    /// Creates a navigation link that presents the destination view when a bound selection
    /// variable equals a given tag value (WIP: drawn at rest, as its label).
    @available(*, deprecated, message: "use NavigationLink(value:label:)")
    public init<V>(destination: Destination, tag: V, selection: Binding<V?>, @ViewBuilder label: () -> Label) where V: Hashable {
        // Active while the selection is its tag.
        self.init(label: label(), destination: destination, isActive: Binding(
            get: { selection.wrappedValue == tag },
            set: { isActive in
                if isActive {
                    selection.wrappedValue = tag
                } else if selection.wrappedValue == tag {
                    selection.wrappedValue = nil
                }
            }
        ))
    }

    /// Creates a navigation link that presents the destination view.
    @available(OpenSwiftUI_v4_0, *)
    public init(@ViewBuilder destination: () -> Destination, @ViewBuilder label: () -> Label) {
        self.init(label: label(), destination: destination())
    }

    @Environment(\.navigationPush)
    private var push

    /// The id of the destination this link pushed and is still pushed.
    @State private var pushed: Int?

    /// How many times its bound value was set by a tap on it.
    @State private var follows = 0

    @Environment(\.linkHost)
    private var links

    @Environment(\.listChoosesValue)
    private var choose

    @Environment(\.isInListRow)
    private var isInListRow

    @Environment(\.linkBadge)
    private var badge

    /// The badge of what its label shows.
    @State private var labelBadge: Text?

    public var body: some View {
        if isInListRow {
            // A list's row: its label in the text colour, and the disclosure indicator at its end.
            button {
                HStack(spacing: ListDisclosure.gap) {
                    // Several things in one label stand in a row, 8 apart (motu's recording of AdvancedList, run
                    // 52295524309: a long line 272 wide, then a text of 23, before the chevron).
                    HStack { label }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .onPreferenceChange(ListRowLinkKey.self) { labelBadge = $0.badge }
                    if let badge = badge ?? labelBadge { badge.foregroundStyle(.secondary) }
                    ListDisclosure()
                }
                // As wide as the row, with no label too (the oracle, motu's recording of its own questions, run
                // 51532585461: a text over a hidden or clear link is in the row's middle).
                .frame(maxWidth: .infinity, alignment: .trailing)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            // The whole row follows it, even where the link itself is hidden behind the row's content.
            .preference(key: ListRowLinkKey.self, value: ListRowLink(follow: leads ? { follow() } : nil, links: 1))
        } else {
            // (In a row's own scroll view: one of that row's links.)
            button { label }.preference(key: ListRowLinkKey.self, value: ListRowLink(links: 1))
        }
    }

    /// Whether it leads somewhere: a link with a nil value does not.
    private var leads: Bool {
        destination != nil || value != nil
    }

    private func follow() {
        if let isActive {
            isActive.wrappedValue = true
            if isActive.wrappedValue {
                // Shown once the view that holds the binding has made its destination again: what that says of the selection
                // is in the page's state as it is made (motu's recording of SwiftUIProgrammaticNavigation, ios-apps run
                // 53223790130: an item that opens being edited). Asked for here, where nothing watches the binding.
                follows += 1
            } else if pushed == nil {
                // A constant binding stays false, and the link still pushes (as the oracle's does).
                show(animated: true)
            }
        } else {
            show(animated: true)
        }
    }

    private func button<L: View>(@ViewBuilder label: () -> L) -> some View {
        Button(action: follow, label: label)
        .disabled(!leads)
        .onAppear { if isActive?.wrappedValue == true, pushed == nil { show(animated: false) } }
        .onDisappear { if let id = pushed, let push { links?.left { push.pop(id) } } }
        .onChange(of: follows) { _, _ in
            if isActive?.wrappedValue == true, pushed == nil { show(animated: true) }
        }
        .onChange(of: isActive?.wrappedValue ?? false) { _, active in
            if active, pushed == nil {
                show(animated: true)
            } else if !active, let id = pushed {
                pushed = nil
                push?.pop(id)
            }
        }
        // What it leads to is made with the link: pushed, it goes on following what the link is made of.
        .onChange(of: MadeDestination(destination)) { _, made in
            if let id = pushed, let destination = made.destination { push?.replace(id, AnyView(destination)) }
        }
    }

    private func show(animated: Bool) {
        // In a split view's list, a value it is selected by is chosen, which shows the next column.
        if let value, choose?(value.value) == true { return }
        if let value { push?.append(value) }
        guard let destination, let push else { return }
        let isActive = isActive
        let state = $pushed
        pushed = push.push(AnyView(destination), animated) {
            state.wrappedValue = nil
            if isActive?.wrappedValue == true { isActive?.wrappedValue = false }
        }
    }
}

@available(*, unavailable)
extension NavigationLink: Sendable {}

/// A destination as it was made, equal to another that shows the same.
struct MadeDestination<Destination: View>: Equatable {
    var destination: Destination?

    init(_ destination: Destination?) { self.destination = destination }

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool { compareValues(lhs.destination, rhs.destination) }
}

@available(OpenSwiftUI_v1_0, *)
extension NavigationLink where Label == Text {
    /// Creates a navigation link that presents a destination view, with a text label that the link
    /// generates from a localized string key.
    public init(_ titleKey: LocalizedStringKey, destination: Destination) {
        self.init(label: Text(titleKey), destination: destination)
    }

    /// Creates a navigation link that presents a destination view, with a text label that the link
    /// generates from a title string.
    @_disfavoredOverload
    public init<S>(_ title: S, destination: Destination) where S: StringProtocol {
        self.init(label: Text(title), destination: destination)
    }

    /// Creates a navigation link that presents a destination view, with a text label that the link
    /// generates from a localized string key.
    @available(OpenSwiftUI_v4_0, *)
    public init(_ titleKey: LocalizedStringKey, @ViewBuilder destination: () -> Destination) {
        self.init(label: Text(titleKey), destination: destination())
    }

    /// Creates a navigation link that presents a destination view, with a text label that the link
    /// generates from a title string.
    @available(OpenSwiftUI_v4_0, *)
    @_disfavoredOverload
    public init<S>(_ title: S, @ViewBuilder destination: () -> Destination) where S: StringProtocol {
        self.init(label: Text(title), destination: destination())
    }
}

// MARK: - NavigationLink, active by a binding

@available(OpenSwiftUI_v1_0, *)
extension NavigationLink {
    /// Creates a navigation link that presents the destination view when a bound selection
    /// variable equals a given tag value.
    @available(*, deprecated, message: "use NavigationLink(value:label:)")
    public init<V>(tag: V, selection: Binding<V?>, @ViewBuilder destination: () -> Destination, @ViewBuilder label: () -> Label) where V: Hashable {
        self.init(destination: destination(), tag: tag, selection: selection, label: label)
    }
}

@available(OpenSwiftUI_v1_0, *)
extension NavigationLink where Label == Text {
    /// Creates a navigation link that presents a destination view when active, with a text label.
    @available(*, deprecated, message: "use NavigationLink(value:label:), or navigationDestination(isPresented:destination:)")
    public init(_ titleKey: LocalizedStringKey, destination: Destination, isActive: Binding<Bool>) {
        self.init(label: Text(titleKey), destination: destination, isActive: isActive)
    }

    /// Creates a navigation link that presents a destination view when active, with a text label.
    @available(*, deprecated, message: "use NavigationLink(value:label:), or navigationDestination(isPresented:destination:)")
    public init(_ titleKey: LocalizedStringKey, isActive: Binding<Bool>, @ViewBuilder destination: () -> Destination) {
        self.init(label: Text(titleKey), destination: destination(), isActive: isActive)
    }

    /// Creates a navigation link that presents a destination view when a bound selection equals its tag, with a text label.
    @available(*, deprecated, message: "use NavigationLink(value:label:), or navigationDestination(isPresented:destination:)")
    public init<V>(_ titleKey: LocalizedStringKey, destination: Destination, tag: V, selection: Binding<V?>) where V: Hashable {
        self.init(destination: destination, tag: tag, selection: selection) { Text(titleKey) }
    }

    /// Creates a navigation link that presents a destination view when a bound selection equals its tag, with a text label.
    @available(*, deprecated, message: "use NavigationLink(value:label:), or navigationDestination(isPresented:destination:)")
    public init<V>(_ titleKey: LocalizedStringKey, tag: V, selection: Binding<V?>, @ViewBuilder destination: () -> Destination) where V: Hashable {
        self.init(destination: destination(), tag: tag, selection: selection) { Text(titleKey) }
    }

    /// Creates a navigation link that presents a destination view when active, with a text label.
    @available(*, deprecated, message: "use NavigationLink(value:label:), or navigationDestination(isPresented:destination:)")
    @_disfavoredOverload
    public init<S>(_ title: S, destination: Destination, isActive: Binding<Bool>) where S: StringProtocol {
        self.init(label: Text(title), destination: destination, isActive: isActive)
    }

    /// Creates a navigation link that presents a destination view when active, with a text label.
    @available(*, deprecated, message: "use NavigationLink(value:label:), or navigationDestination(isPresented:destination:)")
    @_disfavoredOverload
    public init<S>(_ title: S, isActive: Binding<Bool>, @ViewBuilder destination: () -> Destination) where S: StringProtocol {
        self.init(label: Text(title), destination: destination(), isActive: isActive)
    }

    /// Creates a navigation link that presents a destination view when a bound selection equals its tag, with a text label.
    @available(*, deprecated, message: "use NavigationLink(value:label:), or navigationDestination(isPresented:destination:)")
    @_disfavoredOverload
    public init<S, V>(_ title: S, destination: Destination, tag: V, selection: Binding<V?>) where S: StringProtocol, V: Hashable {
        self.init(destination: destination, tag: tag, selection: selection) { Text(title) }
    }

    /// Creates a navigation link that presents a destination view when a bound selection equals its tag, with a text label.
    @available(*, deprecated, message: "use NavigationLink(value:label:), or navigationDestination(isPresented:destination:)")
    @_disfavoredOverload
    public init<S, V>(_ title: S, tag: V, selection: Binding<V?>, @ViewBuilder destination: () -> Destination) where S: StringProtocol, V: Hashable {
        self.init(destination: destination(), tag: tag, selection: selection) { Text(title) }
    }
}

@available(OpenSwiftUI_v4_0, *)
extension NavigationLink where Destination == Never {
    /// Creates a navigation link that presents the view corresponding to a value.
    public init<P>(value: P?, @ViewBuilder label: () -> Label) where P: Hashable {
        self.init(label: label(), destination: nil, value: value.map { .init($0) })
    }

    /// Creates a navigation link that presents the view corresponding to a codable value.
    public init<P>(value: P?, @ViewBuilder label: () -> Label) where P: Decodable, P: Encodable, P: Hashable {
        self.init(label: label(), destination: nil, value: value.map { .init(codable: $0) })
    }
}

@available(OpenSwiftUI_v4_0, *)
extension NavigationLink where Label == Text, Destination == Never {
    /// Creates a navigation link that presents the view corresponding to a value, with a text label
    /// that the link generates from a localized string key.
    public init<P>(_ titleKey: LocalizedStringKey, value: P?) where P: Hashable {
        self.init(label: Text(titleKey), destination: nil, value: value.map { .init($0) })
    }

    /// Creates a navigation link that presents the view corresponding to a value, with a text label
    /// that the link generates from a title string.
    @_disfavoredOverload
    public init<S, P>(_ title: S, value: P?) where S: StringProtocol, P: Hashable {
        self.init(label: Text(title), destination: nil, value: value.map { .init($0) })
    }
}

// MARK: - NavigationButtonInput

struct NavigationButtonInput: ViewInputBoolFlag {}

// MARK: - NavigationLink + isDetailLink

@available(OpenSwiftUI_v1_0, *)
extension NavigationLink {
    /// Sets the navigation link to present its destination as the detail component of the containing
    /// navigation view (WIP: a stack, the only container of an iPhone, does not tell them apart).
    nonisolated public func isDetailLink(_ isDetailLink: Bool) -> some View {
        self
    }
}
