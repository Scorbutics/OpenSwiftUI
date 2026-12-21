//
//  NavigationLink.swift
//  OpenSwiftUI
//
//  Written from the public interface and documentation of SwiftUI (MIT), and the oracle's outputs
//  (motu, oracle/).
//  Status: WIP. A link at rest is a button showing its label (the oracle: an element with the button
//  trait, its label in the accent color). Activating it pushes its destination on the enclosing
//  stack (a value-based link pushes nothing yet), and a link in a list row is drawn as any button.
//

public import OpenSwiftUICore

// MARK: - NavigationLink

/// A view that controls a navigation presentation.
@available(OpenSwiftUI_v1_0, *)
@MainActor
@preconcurrency
public struct NavigationLink<Label, Destination>: View where Label: View, Destination: View {
    let label: Label
    let destination: Destination?

    init(label: Label, destination: Destination?) {
        self.label = label
        self.destination = destination
    }

    /// Creates a navigation link that presents the destination view.
    public init(destination: Destination, @ViewBuilder label: () -> Label) {
        self.init(label: label(), destination: destination)
    }

    /// Creates a navigation link that presents the destination view when active (WIP: drawn at
    /// rest, as its label).
    @available(*, deprecated, message: "use NavigationLink(value:label:), or navigationDestination(isPresented:destination:)")
    public init(destination: Destination, isActive: Binding<Bool>, @ViewBuilder label: () -> Label) {
        self.init(label: label(), destination: destination)
    }

    /// Creates a navigation link that presents the destination view when a bound selection
    /// variable equals a given tag value (WIP: drawn at rest, as its label).
    @available(*, deprecated, message: "use NavigationLink(value:label:)")
    public init<V>(destination: Destination, tag: V, selection: Binding<V?>, @ViewBuilder label: () -> Label) where V: Hashable {
        self.init(label: label(), destination: destination)
    }

    /// Creates a navigation link that presents the destination view.
    @available(OpenSwiftUI_v4_0, *)
    public init(@ViewBuilder destination: () -> Destination, @ViewBuilder label: () -> Label) {
        self.init(label: label(), destination: destination())
    }

    @Environment(\.navigationPush)
    private var push

    public var body: some View {
        Button(action: {
            // A value-based link pushes what a navigationDestination maps its value to: not yet.
            guard let destination, let push else { return }
            push.push(AnyView(destination))
        }) {
            label
        }
    }
}

@available(*, unavailable)
extension NavigationLink: Sendable {}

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

@available(OpenSwiftUI_v4_0, *)
extension NavigationLink where Destination == Never {
    /// Creates a navigation link that presents the view corresponding to a value.
    public init<P>(value: P?, @ViewBuilder label: () -> Label) where P: Hashable {
        self.init(label: label(), destination: nil)
    }

    /// Creates a navigation link that presents the view corresponding to a codable value.
    public init<P>(value: P?, @ViewBuilder label: () -> Label) where P: Decodable, P: Encodable, P: Hashable {
        self.init(label: label(), destination: nil)
    }
}

@available(OpenSwiftUI_v4_0, *)
extension NavigationLink where Label == Text, Destination == Never {
    /// Creates a navigation link that presents the view corresponding to a value, with a text label
    /// that the link generates from a localized string key.
    public init<P>(_ titleKey: LocalizedStringKey, value: P?) where P: Hashable {
        self.init(label: Text(titleKey), destination: nil)
    }

    /// Creates a navigation link that presents the view corresponding to a value, with a text label
    /// that the link generates from a title string.
    @_disfavoredOverload
    public init<S, P>(_ title: S, value: P?) where S: StringProtocol, P: Hashable {
        self.init(label: Text(title), destination: nil)
    }
}

// MARK: - NavigationButtonInput

struct NavigationButtonInput: ViewInputBoolFlag {}
