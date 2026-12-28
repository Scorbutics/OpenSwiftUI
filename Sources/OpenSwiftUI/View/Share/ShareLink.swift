//
//  ShareLink.swift
//  OpenSwiftUI
//
//  Status: WIP. Draws its label as a button does; activating it opens ActivitySheet.swift's sheet. Its preview's image
//  and icon are not shown there.

public import Foundation
public import OpenSwiftUICore

/// A view that controls a sharing presentation.
@available(OpenSwiftUI_v4_0, *)
public struct ShareLink<Data, PreviewImage, PreviewIcon, Label>: View where Data: RandomAccessCollection, Label: View {
    var items: Data
    var label: Label

    @State private var isPresented = false

    public var body: some View {
        #if canImport(Darwin)
        Button(action: {}) { label }
        #else
        Button { isPresented = true } label: { label }
            .sheet(isPresented: $isPresented) {
                _HeadlessActivitySheet(items: Array(items)) { _ in isPresented = false }
                    .presentationDetents([.height(_HeadlessActivitySheet.height)])
            }
        #endif
    }
}

@available(*, unavailable)
extension ShareLink: Sendable {}

@available(OpenSwiftUI_v4_0, *)
extension ShareLink where Data == CollectionOfOne<String>, PreviewImage == Never, PreviewIcon == Never {
    /// Creates an instance that presents the share interface for a string.
    public init(item: String, subject: Text? = nil, message: Text? = nil, @ViewBuilder label: () -> Label) {
        self.items = CollectionOfOne(item)
        self.label = label()
    }
}

@available(OpenSwiftUI_v4_0, *)
extension ShareLink where Data == CollectionOfOne<URL>, PreviewImage == Never, PreviewIcon == Never {
    /// Creates an instance that presents the share interface for a URL.
    public init(item: URL, subject: Text? = nil, message: Text? = nil, @ViewBuilder label: () -> Label) {
        self.items = CollectionOfOne(item)
        self.label = label()
    }
}

@available(OpenSwiftUI_v4_0, *)
extension ShareLink where PreviewImage == Never, PreviewIcon == Never, Data.Element == URL {
    /// Creates an instance that presents the share interface for a collection of URLs.
    public init(items: Data, subject: Text? = nil, message: Text? = nil, @ViewBuilder label: () -> Label) {
        self.init(items: items, label: label())
    }
}

@available(OpenSwiftUI_v4_0, *)
extension ShareLink where PreviewImage == Never, PreviewIcon == Never, Data.Element == String {
    /// Creates an instance that presents the share interface for a collection of strings.
    public init(items: Data, subject: Text? = nil, message: Text? = nil, @ViewBuilder label: () -> Label) {
        self.init(items: items, label: label())
    }
}

/// What can be shared is another framework's to say (Core Transferable): the overlay that has it says so of `offering`.
@_spi(ForOpenSwiftUIOnly)
@available(OpenSwiftUI_v4_0, *)
extension ShareLink {
    public init(offering items: Data, label: Label) {
        self.init(items: items, label: label)
    }
}

@_spi(ForOpenSwiftUIOnly)
@available(OpenSwiftUI_v4_0, *)
extension ShareLink where Label == DefaultShareLinkLabel {
    public init(offering items: Data, title: Text?) {
        self.init(items: items, label: DefaultShareLinkLabel(title: title))
    }
}
