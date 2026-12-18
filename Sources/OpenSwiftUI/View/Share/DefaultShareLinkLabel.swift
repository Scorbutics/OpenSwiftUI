//
//  DefaultShareLinkLabel.swift
//  OpenSwiftUI
//
//  Status: WIP. The label of a share link created with a title or none.

public import Foundation
public import OpenSwiftUICore

/// The label a share link shows when it is not given one: its title beside the share icon, as a
/// ``Label`` lays them out. Without a title, it reads "Share…".
@available(OpenSwiftUI_v4_0, *)
public struct DefaultShareLinkLabel: View {
    var title: Text?

    public var body: some View {
        Label {
            title ?? Text("Share…")
        } icon: {
            Image(systemName: "square.and.arrow.up")
        }
    }
}

@available(OpenSwiftUI_v4_0, *)
extension DefaultShareLinkLabel: Sendable {}

// MARK: - A single item

@available(OpenSwiftUI_v4_0, *)
extension ShareLink where PreviewImage == Never, PreviewIcon == Never, Label == DefaultShareLinkLabel {
    /// Creates an instance that presents the share interface for a URL.
    public init(item: URL, subject: Text? = nil, message: Text? = nil) where Data == CollectionOfOne<URL> {
        self.init(items: CollectionOfOne(item), label: DefaultShareLinkLabel())
    }

    /// Creates an instance that presents the share interface for a string.
    public init(item: String, subject: Text? = nil, message: Text? = nil) where Data == CollectionOfOne<String> {
        self.init(items: CollectionOfOne(item), label: DefaultShareLinkLabel())
    }

    /// Creates an instance, titled with a localized key, that presents the share interface for a URL.
    public init(_ titleKey: LocalizedStringKey, item: URL, subject: Text? = nil, message: Text? = nil) where Data == CollectionOfOne<URL> {
        self.init(items: CollectionOfOne(item), label: DefaultShareLinkLabel(title: Text(titleKey)))
    }

    /// Creates an instance, titled with a localized key, that presents the share interface for a string.
    public init(_ titleKey: LocalizedStringKey, item: String, subject: Text? = nil, message: Text? = nil) where Data == CollectionOfOne<String> {
        self.init(items: CollectionOfOne(item), label: DefaultShareLinkLabel(title: Text(titleKey)))
    }

    /// Creates an instance, titled with a string, that presents the share interface for a URL.
    @_disfavoredOverload
    public init<S>(_ title: S, item: URL, subject: Text? = nil, message: Text? = nil) where Data == CollectionOfOne<URL>, S: StringProtocol {
        self.init(items: CollectionOfOne(item), label: DefaultShareLinkLabel(title: Text(title)))
    }

    /// Creates an instance, titled with a string, that presents the share interface for a string.
    @_disfavoredOverload
    public init<S>(_ title: S, item: String, subject: Text? = nil, message: Text? = nil) where Data == CollectionOfOne<String>, S: StringProtocol {
        self.init(items: CollectionOfOne(item), label: DefaultShareLinkLabel(title: Text(title)))
    }

    /// Creates an instance, titled with a text, that presents the share interface for a URL.
    public init(_ title: Text, item: URL, subject: Text? = nil, message: Text? = nil) where Data == CollectionOfOne<URL> {
        self.init(items: CollectionOfOne(item), label: DefaultShareLinkLabel(title: title))
    }

    /// Creates an instance, titled with a text, that presents the share interface for a string.
    public init(_ title: Text, item: String, subject: Text? = nil, message: Text? = nil) where Data == CollectionOfOne<String> {
        self.init(items: CollectionOfOne(item), label: DefaultShareLinkLabel(title: title))
    }
}

// MARK: - A collection of items

@available(OpenSwiftUI_v4_0, *)
extension ShareLink where PreviewImage == Never, PreviewIcon == Never, Label == DefaultShareLinkLabel, Data.Element == URL {
    /// Creates an instance that presents the share interface for a collection of URLs.
    public init(items: Data, subject: Text? = nil, message: Text? = nil) {
        self.init(items: items, label: DefaultShareLinkLabel())
    }

    public init(_ titleKey: LocalizedStringKey, items: Data, subject: Text? = nil, message: Text? = nil) {
        self.init(items: items, label: DefaultShareLinkLabel(title: Text(titleKey)))
    }

    @_disfavoredOverload
    public init<S>(_ title: S, items: Data, subject: Text? = nil, message: Text? = nil) where S: StringProtocol {
        self.init(items: items, label: DefaultShareLinkLabel(title: Text(title)))
    }

    public init(_ title: Text, items: Data, subject: Text? = nil, message: Text? = nil) {
        self.init(items: items, label: DefaultShareLinkLabel(title: title))
    }
}

@available(OpenSwiftUI_v4_0, *)
extension ShareLink where PreviewImage == Never, PreviewIcon == Never, Label == DefaultShareLinkLabel, Data.Element == String {
    /// Creates an instance that presents the share interface for a collection of strings.
    public init(items: Data, subject: Text? = nil, message: Text? = nil) {
        self.init(items: items, label: DefaultShareLinkLabel())
    }

    public init(_ titleKey: LocalizedStringKey, items: Data, subject: Text? = nil, message: Text? = nil) {
        self.init(items: items, label: DefaultShareLinkLabel(title: Text(titleKey)))
    }

    @_disfavoredOverload
    public init<S>(_ title: S, items: Data, subject: Text? = nil, message: Text? = nil) where S: StringProtocol {
        self.init(items: items, label: DefaultShareLinkLabel(title: Text(title)))
    }

    public init(_ title: Text, items: Data, subject: Text? = nil, message: Text? = nil) {
        self.init(items: items, label: DefaultShareLinkLabel(title: title))
    }
}
