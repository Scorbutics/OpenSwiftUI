//
//  PreviewMacro.swift
//  OpenSwiftUI

#if canImport(DeveloperToolsSupport)
public import DeveloperToolsSupport
import OpenSwiftUICore

/// Creates an Xcode preview from an OpenSwiftUI view.
///
/// The macro registers the view with Xcode Previews.
@available(iOS 13.0, macOS 10.15, tvOS 13.0, watchOS 6.0, *)
@freestanding(declaration)
public macro Preview(
    _ name: String? = nil,
    @OpenSwiftUICore.ViewBuilder body: @escaping @MainActor () -> any OpenSwiftUICore.View
) = #externalMacro(
    module: "OpenSwiftUIMacros",
    type: "PreviewMacro"
)

/// Creates an Xcode preview with traits from an OpenSwiftUI view.
///
/// The macro registers the view and its traits with Xcode Previews.
@available(iOS 17.0, macOS 14.0, tvOS 17.0, watchOS 10.0, *)
@freestanding(declaration)
public macro Preview(
    _ name: String? = nil,
    traits: DeveloperToolsSupport.PreviewTrait<DeveloperToolsSupport.Preview.ViewTraits>,
    _ additionalTraits: DeveloperToolsSupport.PreviewTrait<DeveloperToolsSupport.Preview.ViewTraits>...,
    @OpenSwiftUICore.ViewBuilder body: @escaping @MainActor () -> any OpenSwiftUICore.View
) = #externalMacro(
    module: "OpenSwiftUIMacros",
    type: "PreviewMacro"
)
#else
public import Foundation
public import OpenSwiftUICore

/// A preview, where there are no Xcode Previews (Linux, Windows): its view is type-checked as on
/// Apple platforms, and nothing is registered.
@freestanding(declaration)
public macro Preview(
    _ name: String? = nil,
    @OpenSwiftUICore.ViewBuilder body: @escaping @MainActor () -> any OpenSwiftUICore.View
) = #externalMacro(
    module: "OpenSwiftUIMacros",
    type: "UnregisteredPreviewMacro"
)

/// A preview with traits, which nothing here reads.
@freestanding(declaration)
public macro Preview(
    _ name: String? = nil,
    traits: PreviewTrait<Preview.ViewTraits>,
    _ additionalTraits: PreviewTrait<Preview.ViewTraits>...,
    @OpenSwiftUICore.ViewBuilder body: @escaping @MainActor () -> any OpenSwiftUICore.View
) = #externalMacro(
    module: "OpenSwiftUIMacros",
    type: "UnregisteredPreviewMacro"
)

/// Tags a dynamic property declared inside a `#Preview` body, which the preview's view then owns.
@attached(peer)
public macro Previewable() = #externalMacro(
    module: "OpenSwiftUIMacros",
    type: "PreviewableMacro"
)

/// The previews' own names, as DeveloperToolsSupport documents them.
public struct Preview {
    public struct ViewTraits {}
}

public struct PreviewTrait<T> {
    init() {}
}

extension PreviewTrait where T == Preview.ViewTraits {
    public static var defaultLayout: PreviewTrait { PreviewTrait() }
    public static var sizeThatFitsLayout: PreviewTrait { PreviewTrait() }
    public static func fixedLayout(width: CGFloat, height: CGFloat) -> PreviewTrait { PreviewTrait() }
    public static var portrait: PreviewTrait { PreviewTrait() }
    public static var portraitUpsideDown: PreviewTrait { PreviewTrait() }
    public static var landscapeLeft: PreviewTrait { PreviewTrait() }
    public static var landscapeRight: PreviewTrait { PreviewTrait() }
    public static func modifier(_ modifier: some PreviewModifier) -> PreviewTrait { PreviewTrait() }
}

/// A type that defines an environment in which previews can appear.
@MainActor
@preconcurrency
public protocol PreviewModifier {
    associatedtype Context = Void
    associatedtype Body: OpenSwiftUICore.View
    typealias Content = PreviewModifierContent

    static func makeSharedContext() async throws -> Context

    @OpenSwiftUICore.ViewBuilder
    func body(content: Content, context: Context) -> Body
}

extension PreviewModifier where Context == Void {
    public static func makeSharedContext() async throws {}
}

/// The type-erased content of a preview.
public struct PreviewModifierContent: OpenSwiftUICore.View {
    public var body: some OpenSwiftUICore.View { EmptyView() }
}
#endif
