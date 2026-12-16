//
//  NavigationStack.swift
//  OpenSwiftUI
//
//  Status: WIP. The root of a stack under its bar, at rest: the large title the root asks for with
//  `navigationTitle(_:)`, laid out as an iPhone draws it. Pushing, the path, toolbars, inline and
//  collapsing titles are not implemented.

public import Foundation
public import OpenSwiftUICore

// MARK: - NavigationPath

/// A list of the values pushed on a stack. WIP: always empty, as nothing is pushed yet.
@available(OpenSwiftUI_v4_0, *)
public struct NavigationPath: Equatable {
    public init() {}

    public var count: Int { 0 }

    public var isEmpty: Bool { true }
}

// MARK: - NavigationStack

/// A view that displays a root view and, above it, the title the root view declares.
@available(OpenSwiftUI_v4_0, *)
public struct NavigationStack<Data, Root>: View where Root: View {
    var root: Root

    @State
    private var title: Text?

    public init(@ViewBuilder root: () -> Root) where Data == NavigationPath {
        self.root = root()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            NavigationBar(title: title)
            root.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .onPreferenceChange(NavigationTitleKey.self) { title = $0?.title }
    }
}

@available(*, unavailable)
extension NavigationStack: Sendable {}

// MARK: - NavigationBar

/// The bar at the top of a stack, below the top safe area. With a title it is the iPhone's large title
/// layout: the title's baseline 74⅓ points below the safe area, the content 90⅓ points below it (as an
/// iPhone 16 Pro draws a `NavigationStack` with a `navigationTitle`). Without one, the 44 point bar.
private struct NavigationBar: View {
    var title: Text?

    static let barHeight: CGFloat = 44
    static let largeTitleBaseline: CGFloat = 74 + 1.0 / 3
    static let largeTitleHeight: CGFloat = 90 + 1.0 / 3

    var body: some View {
        if let title {
            ZStack(alignment: .topLeading) {
                Color.clear.frame(height: Self.largeTitleHeight)
                title
                    .font(.largeTitle.bold())
                    .lineLimit(1)
                    .padding(.horizontal, 16)
                    .alignmentGuide(.top) { $0[.firstTextBaseline] - Self.largeTitleBaseline }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Color.clear.frame(height: Self.barHeight)
        }
    }
}

// MARK: - navigationTitle

@available(OpenSwiftUI_v1_0, *)
extension View {
    /// Configures the view's title for purposes of navigation.
    nonisolated public func navigationTitle(_ title: Text) -> some View {
        transformPreference(NavigationTitleKey.self) { value in
            var storage = NavigationTitleStorage(title: title)
            storage.reduce(onto: value)
            value = storage
        }
    }

    /// Configures the view's title for purposes of navigation, using a localized string.
    nonisolated public func navigationTitle(_ titleKey: LocalizedStringKey) -> some View {
        navigationTitle(Text(titleKey))
    }

    /// Configures the view's title for purposes of navigation, using a string.
    @_disfavoredOverload
    nonisolated public func navigationTitle<S>(_ title: S) -> some View where S: StringProtocol {
        navigationTitle(Text(title))
    }
}
