//
//  ShareLink.swift
//  OpenSwiftUI
//
//  Status: WIP. Draws its label as a button does; activating it does nothing yet (there is no share
//  sheet to present).

public import Foundation
public import OpenSwiftUICore

/// A view that controls a sharing presentation.
@available(OpenSwiftUI_v4_0, *)
public struct ShareLink<Data, PreviewImage, PreviewIcon, Label>: View where Data: RandomAccessCollection, Label: View {
    var items: Data
    var label: Label

    public var body: some View {
        Button(action: {}) { label }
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
