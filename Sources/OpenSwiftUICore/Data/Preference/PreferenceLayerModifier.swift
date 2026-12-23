//
//  PreferenceLayerModifier.swift
//  OpenSwiftUICore
//
//  overlayPreferenceValue and backgroundPreferenceValue: a layer made from a preference of the view it
//  is laid over or behind.

import OpenAttributeGraphShims

@available(OpenSwiftUI_v1_0, *)
extension View {
    /// Reads the specified preference value from the view, using it to
    /// produce a second view that is applied as an overlay to the
    /// original view.
    ///
    /// The values of the preference key from both views are combined
    /// and made visible to the parent view.
    @inlinable
    nonisolated public func overlayPreferenceValue<K, V>(
        _ key: K.Type = K.self,
        alignment: Alignment = .center,
        @ViewBuilder _ transform: @escaping (K.Value) -> V
    ) -> some View where K: PreferenceKey, V: View {
        modifier(_OverlayPreferenceModifier<K, V>(alignment: alignment, transform: transform))
    }

    /// Reads the specified preference value from the view, using it to
    /// produce a second view that is applied as the background of the
    /// original view.
    ///
    /// The values of the preference key from both views are combined
    /// and made visible to the parent view.
    @inlinable
    nonisolated public func backgroundPreferenceValue<K, V>(
        _ key: K.Type = K.self,
        alignment: Alignment = .center,
        @ViewBuilder _ transform: @escaping (K.Value) -> V
    ) -> some View where K: PreferenceKey, V: View {
        modifier(_BackgroundPreferenceModifier<K, V>(alignment: alignment, transform: transform))
    }
}

// MARK: - _OverlayPreferenceModifier

@available(OpenSwiftUI_v1_0, *)
@frozen
nonisolated public struct _OverlayPreferenceModifier<Key, Overlay>: ViewModifier, MultiViewModifier, PrimitiveViewModifier where Key: PreferenceKey, Overlay: View {
    public var transform: (Key.Value) -> Overlay

    public var alignment: Alignment

    @inlinable
    public init(alignment: Alignment, @ViewBuilder transform: @escaping (Key.Value) -> Overlay) {
        self.transform = transform
        self.alignment = alignment
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        makePreferenceLayerView(
            Key.self,
            transform: modifier[offset: { .of(&$0.transform) }].value,
            alignment: modifier[offset: { .of(&$0.alignment) }].value,
            inputs: inputs,
            body: body,
            flipOrder: false
        )
    }

    public typealias Body = Never
}

@available(*, unavailable)
extension _OverlayPreferenceModifier: Sendable {}

// MARK: - _BackgroundPreferenceModifier

@available(OpenSwiftUI_v1_0, *)
@frozen
nonisolated public struct _BackgroundPreferenceModifier<Key, Overlay>: ViewModifier, MultiViewModifier, PrimitiveViewModifier where Key: PreferenceKey, Overlay: View {
    public var transform: (Key.Value) -> Overlay

    public var alignment: Alignment

    @inlinable
    public init(alignment: Alignment, @ViewBuilder transform: @escaping (Key.Value) -> Overlay) {
        self.transform = transform
        self.alignment = alignment
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        makePreferenceLayerView(
            Key.self,
            transform: modifier[offset: { .of(&$0.transform) }].value,
            alignment: modifier[offset: { .of(&$0.alignment) }].value,
            inputs: inputs,
            body: body,
            flipOrder: true
        )
    }

    public typealias Body = Never
}

@available(*, unavailable)
extension _BackgroundPreferenceModifier: Sendable {}

// MARK: - The layer

/// The secondary layer `transform` makes from the primary's value of `Key`, which the primary is asked
/// for whether or not the parent asks.
private func makePreferenceLayerView<Key, Layer>(
    _ key: Key.Type,
    transform: Attribute<(Key.Value) -> Layer>,
    alignment: Attribute<Alignment>,
    inputs: _ViewInputs,
    body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs,
    flipOrder: Bool
) -> _ViewOutputs where Key: PreferenceKey, Layer: View {
    let layer = Attribute(PreferenceLayer<Key, Layer>(transform: transform, keyValue: .init()))
    return makeSecondaryLayerView(
        secondaryLayer: layer,
        alignment: alignment,
        inputs: inputs,
        body: { graph, inputs in
            var primaryInputs = inputs
            primaryInputs.preferences.add(Key.self)
            let outputs = body(graph, primaryInputs)
            layer.mutateBody(as: PreferenceLayer<Key, Layer>.self, invalidating: true) {
                $0.$keyValue = outputs[Key.self]
            }
            return outputs
        },
        flipOrder: flipOrder
    )
}

private struct PreferenceLayer<Key, Layer>: Rule, AsyncAttribute where Key: PreferenceKey, Layer: View {
    @Attribute var transform: (Key.Value) -> Layer
    @OptionalAttribute var keyValue: Key.Value?

    var value: Layer {
        transform(keyValue ?? Key.defaultValue)
    }
}
