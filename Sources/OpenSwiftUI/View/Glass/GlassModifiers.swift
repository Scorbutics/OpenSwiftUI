//
//  GlassModifiers.swift
//  OpenSwiftUI
//
//  Written from the public documentation of SwiftUI for iOS 26.
//  Status: WIP: the edge effects, the background that goes on under bars, and the sizes of buttons are taken and change nothing;
//  a concentric corner has its least radius, or its container's shape.

public import Foundation
public import OpenSwiftUICore

// MARK: - Scroll edges

/// How a scroll view's content fades where it goes under a bar.
public struct ScrollEdgeEffectStyle: Hashable, Sendable {
    enum Kind: Sendable { case automatic, hard, soft }

    var kind: Kind

    /// The system's choice.
    public static var automatic: ScrollEdgeEffectStyle { .init(kind: .automatic) }
    /// Cut by a line.
    public static var hard: ScrollEdgeEffectStyle { .init(kind: .hard) }
    /// Little by little.
    public static var soft: ScrollEdgeEffectStyle { .init(kind: .soft) }
}

extension View {
    /// How the scroll views in the view fade at the edges given.
    nonisolated public func scrollEdgeEffectStyle(_ style: ScrollEdgeEffectStyle?, for edges: Edge.Set) -> some View { self }

    /// Whether the scroll views in the view do not fade at the edges given.
    nonisolated public func scrollEdgeEffectHidden(_ hidden: Bool = true, for edges: Edge.Set = .all) -> some View { self }

    /// Goes on with the view under what is over the safe area beside it.
    nonisolated public func backgroundExtensionEffect() -> some View { self }

    /// Goes on with the view under what is over the safe area beside it, when enabled.
    nonisolated public func backgroundExtensionEffect(isEnabled: Bool) -> some View { self }

    /// Shows a view of a bar's kind over or under the view, which keeps clear of it.
    nonisolated public func safeAreaBar(
        edge: VerticalEdge, alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> some View
    ) -> some View {
        safeAreaInset(edge: edge, alignment: alignment, spacing: spacing, content: content)
    }

    /// Shows a view of a bar's kind beside the view, which keeps clear of it.
    nonisolated public func safeAreaBar(
        edge: HorizontalEdge, alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> some View
    ) -> some View {
        safeAreaInset(edge: edge, alignment: alignment, spacing: spacing, content: content)
    }
}

// MARK: - Concentric corners

extension Edge {
    /// A corner of a rectangle.
    public enum Corner: Int8, CaseIterable, Hashable, Sendable {
        case topLeading, topTrailing, bottomLeading, bottomTrailing
    }
}

extension Edge.Corner {
    /// How round a corner is.
    public struct Style: Equatable, Sendable {
        enum Kind: Equatable, Sendable { case fixed(CGFloat), concentric(CGFloat?) }

        var kind: Kind

        /// As round as it is said.
        public static func fixed(_ radius: CGFloat) -> Style { .init(kind: .fixed(radius)) }
        /// As its container's corner, as far inside it as it is.
        public static var concentric: Style { .init(kind: .concentric(nil)) }
        /// The same, and at least as round as it is said.
        public static func concentric(minimum: CGFloat) -> Style { .init(kind: .concentric(minimum)) }
        /// The same, as round at least as another corner would be.
        @_disfavoredOverload
        public static func concentric(minimum: Style) -> Style {
            switch minimum.kind { case let .fixed(radius), let .concentric(radius?): concentric(minimum: radius); case .concentric: .concentric }
        }
    }
}

/// A rectangle whose corners follow those of the shape it is in.
public struct ConcentricRectangle: Shape {
    var corners: [Edge.Corner.Style]
    var isUniform: Bool

    nonisolated public init() { self.init(corners: .concentric) }

    nonisolated public init(corners: Edge.Corner.Style, isUniform: Bool = false) {
        self.corners = Array(repeating: corners, count: 4)
        self.isUniform = isUniform
    }

    nonisolated public init(
        topLeadingCorner: Edge.Corner.Style = .concentric, topTrailingCorner: Edge.Corner.Style = .concentric,
        bottomLeadingCorner: Edge.Corner.Style = .concentric, bottomTrailingCorner: Edge.Corner.Style = .concentric
    ) {
        corners = [topLeadingCorner, topTrailingCorner, bottomLeadingCorner, bottomTrailingCorner]
        isUniform = false
    }

    nonisolated public func path(in rect: CGRect) -> Path {
        let radii: [CGFloat?] = corners.map {
            switch $0.kind {
            case let .fixed(radius): radius
            case let .concentric(minimum): minimum
            }
        }
        guard radii.contains(where: { $0 != nil }) else { return ContainerRelativeShape().path(in: rect) }
        let all = isUniform ? Array(repeating: radii.compactMap { $0 }.max() ?? 0, count: 4) : radii.map { $0 ?? 0 }
        return UnevenRoundedRectangle(
            topLeadingRadius: all[0], bottomLeadingRadius: all[2], bottomTrailingRadius: all[3], topTrailingRadius: all[1], style: .continuous
        ).path(in: rect)
    }
}

extension Shape where Self == ConcentricRectangle {
    /// A rectangle whose corners follow those of the shape it is in.
    public static func rect(corners: Edge.Corner.Style, isUniform: Bool = false) -> ConcentricRectangle {
        ConcentricRectangle(corners: corners, isUniform: isUniform)
    }
}

// MARK: - Buttons and lists

/// How wide a button is.
public struct ButtonSizing: Hashable, Sendable {
    enum Kind: Sendable { case automatic, flexible, fitted }

    var kind: Kind

    /// The system's choice.
    public static let automatic = ButtonSizing(kind: .automatic)
    /// As wide as it can be.
    public static let flexible = ButtonSizing(kind: .flexible)
    /// As its label.
    public static let fitted = ButtonSizing(kind: .fitted)
}

/// The label a button of a role has when it is given none.
public struct DefaultButtonLabel: View {
    var role: ButtonRole?

    public var body: some View {
        switch role {
        case .cancel: Text("Cancel")
        case .destructive: Text("Delete")
        case .close: Label("Close", systemImage: "xmark")
        case .confirm: Label("Done", systemImage: "checkmark")
        default: EmptyView()
        }
    }
}

extension Button where Label == DefaultButtonLabel {
    /// A button of a role, with the system's label for it.
    nonisolated public init(role: ButtonRole, action: @escaping @MainActor () -> Void) {
        self.init(role: role, action: action) { DefaultButtonLabel(role: role) }
    }
}

extension View {
    /// How wide the buttons in the view are.
    nonisolated public func buttonSizing(_ sizing: ButtonSizing) -> some View { self }

    /// How far a list's sections are from its edges.
    nonisolated public func listSectionIndexVisibility(_ visibility: Visibility) -> some View { self }
    nonisolated public func sectionIndexLabel(_ label: Text?) -> some View { self }
    @_disfavoredOverload nonisolated public func sectionIndexLabel<S>(_ label: S?) -> some View where S: StringProtocol { self }
    nonisolated public func sectionIndexLabel(_ label: LocalizedStringKey?) -> some View { self }

    nonisolated public func listSectionMargins(_ edges: Edge.Set = .all, _ length: CGFloat?) -> some View { self }

    /// How far a label's title is from its icon.
    nonisolated public func labelIconToTitleSpacing(_ spacing: CGFloat) -> some View { environment(\.labelIconToTitleSpacing, spacing) }

    /// How wide the room of a label's icon is.
    nonisolated public func labelReservedIconWidth(_ value: CGFloat) -> some View { self }
}
