//
//  PresentationSizing.swift
//  OpenSwiftUI
//
//  Written from the public interface and documentation of SwiftUI (MIT).
//  Status: names only. A presented sheet keeps its automatic size (on iPhone, iOS ignores these too).
//

public import OpenCoreGraphicsShims
public import OpenSwiftUICore

/// A type that defines the size of the presentation content and how the presentation size adjusts to
/// its content's size changing.
@available(OpenSwiftUI_v6_0, *)
public protocol PresentationSizing {
    func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize
}

/// A proxy to a view provided to the presentation with a defined presentation size.
@available(OpenSwiftUI_v6_0, *)
public struct PresentationSizingRoot {
    let size: @MainActor (ProposedViewSize) -> CGSize

    @MainActor
    public func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize { size(proposal) }
}

/// Contextual information about a presentation.
@available(OpenSwiftUI_v6_0, *)
public struct PresentationSizingContext {}

@available(OpenSwiftUI_v6_0, *)
extension PresentationSizing {
    public func sticky(horizontal: Bool = false, vertical: Bool = false) -> some PresentationSizing { self }

    public func fitted(horizontal: Bool, vertical: Bool) -> some PresentationSizing { self }
}

@available(OpenSwiftUI_v6_0, *)
public struct AutomaticPresentationSizing: PresentationSizing, Sendable {
    public func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize { .unspecified }
}

@available(OpenSwiftUI_v6_0, *)
public struct FormPresentationSizing: PresentationSizing, Sendable {
    public func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize { .unspecified }
}

@available(OpenSwiftUI_v6_0, *)
public struct PagePresentationSizing: PresentationSizing, Sendable {
    public func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize { .unspecified }
}

@available(OpenSwiftUI_v6_0, *)
public struct FittedPresentationSizing: PresentationSizing, Sendable {
    public func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize { .unspecified }
}

@available(OpenSwiftUI_v6_0, *)
extension PresentationSizing where Self == AutomaticPresentationSizing {
    public static var automatic: AutomaticPresentationSizing { .init() }
}

@available(OpenSwiftUI_v6_0, *)
extension PresentationSizing where Self == FormPresentationSizing {
    public static var form: FormPresentationSizing { .init() }
}

@available(OpenSwiftUI_v6_0, *)
extension PresentationSizing where Self == PagePresentationSizing {
    public static var page: PagePresentationSizing { .init() }
}

@available(OpenSwiftUI_v6_0, *)
extension PresentationSizing where Self == FittedPresentationSizing {
    public static var fitted: FittedPresentationSizing { .init() }
}

@available(OpenSwiftUI_v6_0, *)
extension View {
    /// Sets the sizing of the containing presentation.
    nonisolated public func presentationSizing(_ sizing: some PresentationSizing) -> some View { self }
}
