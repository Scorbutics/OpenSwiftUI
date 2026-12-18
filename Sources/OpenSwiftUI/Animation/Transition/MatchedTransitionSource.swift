//
//  MatchedTransitionSource.swift
//  OpenSwiftUI
//
//  Written from the public interface and documentation of SwiftUI (MIT).
//  Status: WIP. A matched transition source is drawn with its configuration at rest: the oracle
//  draws `source.background(Color.yellow)` behind the source's view when no transition runs. The
//  zoom transition from the source is not drawn yet.
//

public import OpenSwiftUICore

// MARK: - Configuration

/// A source's configuration, resolved: what is drawn with the source's view.
@available(OpenSwiftUI_v6_0, *)
public struct _ResolvedMatchedTransitionSourceConfiguration: @unchecked Sendable {
    var background: AnyShapeStyle?
    var clip: ((AnyView) -> AnyView)?
    var shadow: (color: Color, radius: CGFloat, x: CGFloat, y: CGFloat)?

    init() {}
}

/// A configuration of a matched transition source: its background, clip shape and shadow.
@available(OpenSwiftUI_v6_0, *)
public protocol MatchedTransitionSourceConfiguration: Sendable {
    func _update(configuration: inout _ResolvedMatchedTransitionSourceConfiguration)
}

/// The configuration a source has when none is given.
@available(OpenSwiftUI_v6_0, *)
public struct EmptyMatchedTransitionSourceConfiguration: MatchedTransitionSourceConfiguration {
    public func _update(configuration: inout _ResolvedMatchedTransitionSourceConfiguration) {}
}

/// A configuration, then one more change to it.
@available(OpenSwiftUI_v6_0, *)
private struct UpdatedMatchedTransitionSourceConfiguration<Base>: MatchedTransitionSourceConfiguration, @unchecked Sendable
    where Base: MatchedTransitionSourceConfiguration {
    var base: Base
    var update: (inout _ResolvedMatchedTransitionSourceConfiguration) -> Void

    func _update(configuration: inout _ResolvedMatchedTransitionSourceConfiguration) {
        base._update(configuration: &configuration)
        update(&configuration)
    }
}

@available(OpenSwiftUI_v6_0, *)
extension MatchedTransitionSourceConfiguration {
    private func updating(
        _ update: @escaping (inout _ResolvedMatchedTransitionSourceConfiguration) -> Void
    ) -> some MatchedTransitionSourceConfiguration {
        UpdatedMatchedTransitionSourceConfiguration(base: self, update: update)
    }

    /// Draws a shadow under the source.
    public func shadow(
        color: Color = Color(.sRGBLinear, white: 0, opacity: 0.33),
        radius: CGFloat,
        x: CGFloat = 0,
        y: CGFloat = 0
    ) -> some MatchedTransitionSourceConfiguration {
        updating { $0.shadow = (color, radius, x, y) }
    }

    /// Clips the source to a rounded rectangle.
    public func clipShape(_ shape: RoundedRectangle) -> some MatchedTransitionSourceConfiguration {
        updating { $0.clip = { AnyView($0.clipShape(shape)) } }
    }

    /// Clips the source to a shape.
    public func clipShape<S>(_ shape: S) -> some MatchedTransitionSourceConfiguration where S: Shape {
        updating { $0.clip = { AnyView($0.clipShape(shape)) } }
    }

    /// Draws a colour behind the source.
    public func background(_ style: Color) -> some MatchedTransitionSourceConfiguration {
        updating { $0.background = AnyShapeStyle(style) }
    }

    /// Draws a style behind the source.
    public func background<S>(_ style: S) -> some MatchedTransitionSourceConfiguration where S: ShapeStyle {
        updating { $0.background = AnyShapeStyle(style) }
    }
}

// MARK: - View + matchedTransitionSource

@available(OpenSwiftUI_v6_0, *)
extension View {
    /// Identifies this view as the source of a navigation transition, such as a zoom transition.
    nonisolated public func matchedTransitionSource(id: some Hashable, in namespace: Namespace.ID) -> some View {
        self
    }

    /// Identifies this view as the source of a navigation transition, with the configuration it is
    /// drawn with.
    nonisolated public func matchedTransitionSource(
        id: some Hashable,
        in namespace: Namespace.ID,
        configuration: (EmptyMatchedTransitionSourceConfiguration) -> some MatchedTransitionSourceConfiguration
    ) -> some View {
        var resolved = _ResolvedMatchedTransitionSourceConfiguration()
        configuration(EmptyMatchedTransitionSourceConfiguration())._update(configuration: &resolved)
        return MatchedTransitionSourceView(content: self, configuration: resolved)
    }
}

/// A source drawn with its configuration: its background, then its clip, then its shadow.
private struct MatchedTransitionSourceView<Content>: View where Content: View {
    var content: Content
    var configuration: _ResolvedMatchedTransitionSourceConfiguration

    var body: some View {
        var view = AnyView(content)
        if let background = configuration.background {
            view = AnyView(view.background(background))
        }
        if let clip = configuration.clip {
            view = clip(view)
        }
        if let shadow = configuration.shadow {
            view = AnyView(view.shadow(color: shadow.color, radius: shadow.radius, x: shadow.x, y: shadow.y))
        }
        return view
    }
}
