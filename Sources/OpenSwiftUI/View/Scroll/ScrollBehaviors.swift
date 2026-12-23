//
//  ScrollBehaviors.swift
//  OpenSwiftUI
//
//  Written from the public interface and documentation of SwiftUI (MIT).
//  Status: the scroll configuration modifiers are recorded in the environment. Nothing reads them
//  yet: ScrollView draws at its initial position, without indicators, bounce or a refresh control,
//  so at rest a configured view draws as it is (as the oracle draws it).
//

public import Foundation
public import OpenSwiftUICore

// MARK: - Types

/// The ways that a scrollable view can bounce when it reaches the end of its content.
@available(OpenSwiftUI_v4_0, *)
public struct ScrollBounceBehavior: Sendable {
    enum Role: Sendable { case automatic, always, basedOnSize }

    let role: Role

    /// The automatic behavior.
    public static var automatic: ScrollBounceBehavior { .init(role: .automatic) }

    /// The scrollable view always bounces along the specified axis.
    public static var always: ScrollBounceBehavior { .init(role: .always) }

    /// The scrollable view bounces when its content is large enough to require scrolling.
    public static var basedOnSize: ScrollBounceBehavior { .init(role: .basedOnSize) }
}

/// The visibility of scroll indicators of a UI element.
@available(OpenSwiftUI_v4_0, *)
public struct ScrollIndicatorVisibility: Equatable, Sendable {
    enum Role: Sendable { case automatic, visible, hidden, never }

    let role: Role

    /// Scroll indicator visibility depends on the policies of the component accepting the
    /// visibility configuration.
    public static var automatic: ScrollIndicatorVisibility { .init(role: .automatic) }

    /// Show the scroll indicators.
    public static var visible: ScrollIndicatorVisibility { .init(role: .visible) }

    /// Hide the scroll indicators.
    public static var hidden: ScrollIndicatorVisibility { .init(role: .hidden) }

    /// Scroll indicators should never be visible.
    public static var never: ScrollIndicatorVisibility { .init(role: .never) }
}

/// The ways that scrollable content can interact with the software keyboard.
@available(OpenSwiftUI_v4_0, *)
public struct ScrollDismissesKeyboardMode: Hashable, Sendable {
    enum Role: Hashable, Sendable { case automatic, immediately, interactively, never }

    let role: Role

    /// Determine the mode automatically based on the surrounding context.
    public static var automatic: ScrollDismissesKeyboardMode { .init(role: .automatic) }

    /// Dismiss the keyboard as soon as scrolling starts.
    public static var immediately: ScrollDismissesKeyboardMode { .init(role: .immediately) }

    /// Enable people to interactively dismiss the keyboard as part of the scroll operation.
    public static var interactively: ScrollDismissesKeyboardMode { .init(role: .interactively) }

    /// Never dismiss the keyboard automatically as a result of scrolling.
    public static var never: ScrollDismissesKeyboardMode { .init(role: .never) }
}

/// An action that initiates a refresh operation.
@available(OpenSwiftUI_v3_0, *)
public struct RefreshAction: Sendable {
    let action: @Sendable () async -> Void

    /// Initiates a refresh action.
    public func callAsFunction() async {
        await action()
    }
}

// MARK: - Environment

struct ScrollConfiguration {
    var verticalBounce = ScrollBounceBehavior.automatic
    var horizontalBounce = ScrollBounceBehavior.automatic
    var verticalIndicators = ScrollIndicatorVisibility.automatic
    var horizontalIndicators = ScrollIndicatorVisibility.automatic
    var dismissesKeyboard = ScrollDismissesKeyboardMode.automatic
    var contentBackground = Visibility.automatic
    var clipDisabled = false
    var defaultAnchor: UnitPoint?
    var targetBehavior: (any ScrollTargetBehavior)?
    var contentMargins = EdgeInsets()
}

private struct ScrollConfigurationKey: EnvironmentKey {
    static var defaultValue: ScrollConfiguration { .init() }
}

private struct IsScrollEnabledKey: EnvironmentKey {
    static var defaultValue: Bool { true }
}

private struct RefreshActionKey: EnvironmentKey {
    static var defaultValue: RefreshAction? { nil }
}

extension EnvironmentValues {
    var scrollConfiguration: ScrollConfiguration {
        get { self[ScrollConfigurationKey.self] }
        set { self[ScrollConfigurationKey.self] = newValue }
    }
}

@available(OpenSwiftUI_v4_0, *)
extension EnvironmentValues {
    /// A Boolean value that indicates whether any scroll views associated with this environment
    /// allow scrolling to occur.
    public var isScrollEnabled: Bool {
        get { self[IsScrollEnabledKey.self] }
        set { self[IsScrollEnabledKey.self] = newValue }
    }

    /// The way that scrollable content interacts with the software keyboard.
    public var scrollDismissesKeyboardMode: ScrollDismissesKeyboardMode {
        get { scrollConfiguration.dismissesKeyboard }
        set { scrollConfiguration.dismissesKeyboard = newValue }
    }
}

@available(OpenSwiftUI_v3_0, *)
extension EnvironmentValues {
    /// A refresh action stored in a view's environment.
    public var refresh: RefreshAction? {
        get { self[RefreshActionKey.self] }
        set { self[RefreshActionKey.self] = newValue }
    }
}

// MARK: - Modifiers

@available(OpenSwiftUI_v4_0, *)
extension View {
    /// Configures the bounce behavior of scrollable views along the specified axis.
    nonisolated public func scrollBounceBehavior(
        _ behavior: ScrollBounceBehavior,
        axes: Axis.Set = [.vertical]
    ) -> some View {
        transformEnvironment(\.scrollConfiguration) { configuration in
            if axes.contains(.vertical) { configuration.verticalBounce = behavior }
            if axes.contains(.horizontal) { configuration.horizontalBounce = behavior }
        }
    }

    /// Sets the visibility of scroll indicators within this view.
    nonisolated public func scrollIndicators(
        _ visibility: ScrollIndicatorVisibility,
        axes: Axis.Set = [.vertical, .horizontal]
    ) -> some View {
        transformEnvironment(\.scrollConfiguration) { configuration in
            if axes.contains(.vertical) { configuration.verticalIndicators = visibility }
            if axes.contains(.horizontal) { configuration.horizontalIndicators = visibility }
        }
    }

    /// Disables or enables scrolling in scrollable views.
    nonisolated public func scrollDisabled(_ disabled: Bool) -> some View {
        transformEnvironment(\.isScrollEnabled) { $0 = $0 && !disabled }
    }

    /// Configures the behavior in which scrollable content interacts with the software keyboard.
    nonisolated public func scrollDismissesKeyboard(_ mode: ScrollDismissesKeyboardMode) -> some View {
        environment(\.scrollDismissesKeyboardMode, mode)
    }

    /// Specifies the visibility of the background for scrollable views within this view.
    nonisolated public func scrollContentBackground(_ visibility: Visibility) -> some View {
        transformEnvironment(\.scrollConfiguration) { $0.contentBackground = visibility }
    }
}

@available(OpenSwiftUI_v5_0, *)
extension View {
    /// Sets whether a scroll view clips its content to its bounds.
    nonisolated public func scrollClipDisabled(_ disabled: Bool = true) -> some View {
        transformEnvironment(\.scrollConfiguration) { $0.clipDisabled = disabled }
    }

    /// Associates an anchor to control which part of the scroll view's content should be rendered
    /// by default.
    nonisolated public func defaultScrollAnchor(_ anchor: UnitPoint?) -> some View {
        transformEnvironment(\.scrollConfiguration) { $0.defaultAnchor = anchor }
    }

    /// Associates an anchor to control the position of a scroll view in a particular circumstance. Only the
    /// first offset is placed by it: the content's size changes, and a smaller content's place, are not.
    nonisolated public func defaultScrollAnchor(_ anchor: UnitPoint?, for role: ScrollAnchorRole) -> some View {
        transformEnvironment(\.scrollConfiguration) { if role == .initialOffset { $0.defaultAnchor = anchor } }
    }

    /// Associates a binding to be updated when a scroll view within this view scrolls: kept by no one, the
    /// scroll view neither moves to the view the binding names nor tells it which one shows.
    nonisolated public func scrollPosition(id: Binding<(some Hashable)?>, anchor: UnitPoint? = nil) -> some View {
        self
    }
}

@available(OpenSwiftUI_v3_0, *)
extension View {
    /// Marks this view as refreshable.
    nonisolated public func refreshable(action: @escaping @Sendable () async -> Void) -> some View {
        environment(\.refresh, RefreshAction(action: action))
    }
}

/// A type defining the role of a scroll anchor.
@available(OpenSwiftUI_v6_0, *)
public struct ScrollAnchorRole: Hashable, Sendable {
    private enum Role { case initialOffset, sizeChanges, alignment }

    private let role: Role

    /// The anchor that applies to the initial offset of the scroll view.
    public static var initialOffset: ScrollAnchorRole { .init(role: .initialOffset) }

    /// The anchor that applies when the content or container size changes.
    public static var sizeChanges: ScrollAnchorRole { .init(role: .sizeChanges) }

    /// The anchor that applies to content smaller than the scroll view.
    public static var alignment: ScrollAnchorRole { .init(role: .alignment) }
}
