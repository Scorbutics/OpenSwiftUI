//
//  AssetResource.swift
//  OpenSwiftUICore
//
//  ColorResource and ImageResource, which Apple's DeveloperToolsSupport declares: what the names Xcode
//  generates for an asset catalog are values of (`Color(.brand)`, `Image(.logo)`).
//

#if !canImport(DeveloperToolsSupport)

public import Foundation

/// A color resource: a named color of a bundle's asset catalog.
public struct ColorResource: Hashable, Sendable {
    public let _name: String
    public let _bundle: Bundle

    public init(name: String, bundle: Bundle) {
        self._name = name
        self._bundle = bundle
    }
}

/// An image resource: a named image of a bundle's asset catalog.
public struct ImageResource: Hashable, Sendable {
    public let _name: String
    public let _bundle: Bundle

    public init(name: String, bundle: Bundle) {
        self._name = name
        self._bundle = bundle
    }
}

@available(OpenSwiftUI_v5_0, *)
extension Color {
    /// Initialize a `Color` with a color resource.
    public init(_ resource: ColorResource) {
        self.init(resource._name, bundle: resource._bundle)
    }
}

@available(OpenSwiftUI_v5_0, *)
extension Image {
    /// Initialize an `Image` with an image resource.
    public init(_ resource: ImageResource) {
        self.init(resource._name, bundle: resource._bundle)
    }
}

#endif
