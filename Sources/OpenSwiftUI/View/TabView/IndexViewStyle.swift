//
//  IndexViewStyle.swift
//  OpenSwiftUI
//
//  Written from the public interface (MIT).

public import OpenSwiftUICore

// MARK: - IndexViewStyle

/// Defines the implementation of all `IndexView` instances within a view
/// hierarchy.
@available(OpenSwiftUI_v2_0, *)
@available(macOS, unavailable)
public protocol IndexViewStyle {
    associatedtype _Body: View

    @ViewBuilder
    func _makeBody(configuration: _Configuration) -> _Body

    typealias _Configuration = _IndexViewStyleConfiguration
}

@available(OpenSwiftUI_v2_0, *)
@available(macOS, unavailable)
public struct _IndexViewStyleConfiguration {}

@available(*, unavailable)
extension _IndexViewStyleConfiguration: Sendable {}

// MARK: - PageIndexViewStyle

/// An index view style that places a page index view over its content.
@available(OpenSwiftUI_v2_0, *)
@available(macOS, unavailable)
public struct PageIndexViewStyle: IndexViewStyle {
    /// The background style for the page index view.
    public struct BackgroundDisplayMode: Sendable, Equatable {
        enum Mode { case automatic, interactive, always, never }
        var mode: Mode

        public static let automatic = BackgroundDisplayMode(mode: .automatic)
        @available(watchOS, unavailable)
        public static let interactive = BackgroundDisplayMode(mode: .interactive)
        @available(watchOS, unavailable)
        public static let always = BackgroundDisplayMode(mode: .always)
        public static let never = BackgroundDisplayMode(mode: .never)
    }

    var backgroundDisplayMode: BackgroundDisplayMode

    /// Creates a page index view style.
    public init(backgroundDisplayMode: BackgroundDisplayMode = .automatic) {
        self.backgroundDisplayMode = backgroundDisplayMode
    }

    public func _makeBody(configuration: _Configuration) -> some View {
        EmptyView()
    }
}

@available(*, unavailable)
extension PageIndexViewStyle: Sendable {}

@available(OpenSwiftUI_v2_0, *)
@available(macOS, unavailable)
extension IndexViewStyle where Self == PageIndexViewStyle {
    /// An index view style that places a page index view over its content.
    @_alwaysEmitIntoClient
    public static var page: PageIndexViewStyle { .init() }

    /// An index view style that places a page index view over its content.
    @_alwaysEmitIntoClient
    public static func page(backgroundDisplayMode: PageIndexViewStyle.BackgroundDisplayMode) -> PageIndexViewStyle {
        .init(backgroundDisplayMode: backgroundDisplayMode)
    }
}

// MARK: - View + indexViewStyle

private struct IndexViewStyleKey: EnvironmentKey {
    static var defaultValue: PageIndexViewStyle.BackgroundDisplayMode? { nil }
}

extension EnvironmentValues {
    /// The page index background a tab view in page style shows, as
    /// `indexViewStyle(_:)` set it.
    var pageIndexBackgroundDisplayMode: PageIndexViewStyle.BackgroundDisplayMode? {
        get { self[IndexViewStyleKey.self] }
        set { self[IndexViewStyleKey.self] = newValue }
    }
}

@available(OpenSwiftUI_v2_0, *)
@available(macOS, unavailable)
extension View {
    /// Sets the style for the index view within the current environment.
    nonisolated public func indexViewStyle<S>(_ style: S) -> some View where S: IndexViewStyle {
        environment(\.pageIndexBackgroundDisplayMode, (style as? PageIndexViewStyle)?.backgroundDisplayMode)
    }
}
