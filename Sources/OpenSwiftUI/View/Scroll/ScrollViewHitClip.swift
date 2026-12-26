//
//  ScrollViewHitClip.swift
//  OpenSwiftUI
//
//  Written from the public documentation of UIKit (MIT): a view's subviews are given no touch outside its bounds, so what
//  is scrolled out of a scroll view leaves its touches to what is drawn there (a header above it).

#if !(canImport(CoreText) && canImport(Darwin))
import OpenAttributeGraphShims
import OpenCoreGraphicsShims
@_spi(ForOpenSwiftUIOnly)
import OpenSwiftUICore

/// Keeps a scroll view's content from the touches outside its viewport.
struct ScrollViewHitClip: MultiViewModifier, PrimitiveViewModifier, ContentResponder {
    /// How far past its size the content goes on, under the bars.
    var outsets: EdgeInsets

    nonisolated static func _makeView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        if inputs.preferences.contains(ViewRespondersKey.self) {
            outputs[ViewRespondersKey.self] = Attribute(ScrollViewHitClipFilter(
                modifier: modifier.value,
                position: inputs.animatedPosition(),
                size: inputs.animatedSize(),
                transform: inputs.transform,
                children: outputs.viewResponders(),
                inputs: inputs,
                viewSubgraph: Subgraph.current!
            ))
        }
        return outputs
    }

    func contains(points: UnsafeBufferPointer<PlatformPoint>, size: CGSize) -> BitVector64 {
        contentPath(size: size).contains(points: points, eoFill: false)
    }

    func contentPath(size: CGSize) -> Path {
        Path(CGRect(
            x: -outsets.leading, y: -outsets.top,
            width: size.width + outsets.leading + outsets.trailing,
            height: size.height + outsets.top + outsets.bottom
        ))
    }
}

private final class ScrollViewHitClipResponder: DefaultLayoutViewResponder {
    var helper = ContentResponderHelper<ScrollViewHitClip>()

    override func containsGlobalPoints(
        _ points: [PlatformPoint],
        cacheKey: UInt32?,
        options: ContainsPointsOptions
    ) -> ContainsPointsResult {
        let bounds = helper.containsGlobalPoints(points, cacheKey: cacheKey, options: options, children: children)
        guard !bounds.mask.isEmpty else { return ContainsPointsResult(mask: [], priority: 0, children: []) }
        var result = super.containsGlobalPoints(points, cacheKey: cacheKey, options: options)
        result.mask.formIntersection(bounds.mask)
        return result
    }
}

private struct ScrollViewHitClipFilter: StatefulRule {
    @Attribute var modifier: ScrollViewHitClip
    @Attribute var position: CGPoint
    @Attribute var size: ViewSize
    @Attribute var transform: ViewTransform
    @Attribute var children: [ViewResponder]
    var inputs: _ViewInputs
    var viewSubgraph: Subgraph
    lazy var responder: ScrollViewHitClipResponder = {
        viewSubgraph.apply { ScrollViewHitClipResponder(inputs: inputs) }
    }()

    typealias Value = [ViewResponder]

    mutating func updateValue() {
        responder.helper.update(
            data: $modifier.changedValue(),
            size: $size.changedValue(),
            position: $position.changedValue(),
            transform: $transform.changedValue(),
            parent: responder
        )
        responder.updateChildren($children.changedValue())
        if !hasValue { value = [responder] }
    }
}
#endif
