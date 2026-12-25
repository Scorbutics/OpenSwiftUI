//
//  ScrollIDRegistry.swift
//  OpenSwiftUICore
//
//  How a ScrollViewReader finds a view by its identity, off UIKit: the stacks inside the reader tell it which views they
//  lay out and where, and the scroll views around one move their content to show it.
//  Written from the public documentation of SwiftUI (MIT).

package import OpenAttributeGraphShims
package import OpenCoreGraphicsShims

// MARK: - ScrollHost

/// A scroll view, as the views in it know it.
package final class ScrollHost {
    /// The scroll view around this one.
    package weak var parent: ScrollHost?

    /// Where its content begins, in the coordinates its views are laid out in.
    fileprivate var origin: WeakAttribute<ViewOrigin>?

    package init() {}

    /// Moves the content so that a rectangle in its coordinates is where the anchor has it, just in view without one:
    /// false while the scroll view has no size to show it in.
    package var show: ((CGRect, UnitPoint?) -> Bool)?

    /// What it was asked to show before it had one.
    private var waiting: (CGRect, UnitPoint?)?

    package func scroll(to rect: CGRect, anchor: UnitPoint?) {
        waiting = show?(rect, anchor) == true ? nil : (rect, anchor)
    }

    package func showWaiting() {
        if let (rect, anchor) = waiting { scroll(to: rect, anchor: anchor) }
    }
}

private struct ScrollHostKey: EnvironmentKey {
    static var defaultValue: ScrollHost? { nil }
}

extension EnvironmentValues {
    package var scrollHost: ScrollHost? {
        get { self[ScrollHostKey.self] }
        set { self[ScrollHostKey.self] = newValue }
    }
}

/// Tells a scroll view where its content begins.
package struct ScrollContentOrigin: MultiViewModifier, PrimitiveViewModifier {
    var host: ScrollHost

    package init(host: ScrollHost) { self.host = host }

    nonisolated package static func _makeView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var inputs = inputs
        if inputs.needsGeometry {
            inputs.position = Attribute(ToldOrigin(position: inputs.position, host: modifier.value[offset: { .of(&$0.host) }]))
        }
        return body(_Graph(), inputs)
    }
}

/// The content's position, said to its scroll view whenever it is asked for.
private struct ToldOrigin: Rule {
    @Attribute var position: ViewOrigin
    @Attribute var host: ScrollHost

    var value: ViewOrigin {
        host.origin = WeakAttribute($position)
        return position
    }
}

/// Where a stack's views are, said to the reader around it whenever it is asked for.
struct RegisteredGeometries: Rule {
    @Attribute var geometries: [ViewGeometry]
    @Attribute var registry: ScrollIDRegistry
    var info: Attribute<DynamicContainer.Info>?
    let environment: Attribute<EnvironmentValues>

    var value: [ViewGeometry] {
        if let info { registry.append(info: info, geometries: $geometries, environment: environment) }
        return geometries
    }
}

// MARK: - ScrollIDRegistry

/// The views a ScrollViewReader's proxy can scroll to.
package final class ScrollIDRegistry {
    private struct Stack {
        var info: WeakAttribute<DynamicContainer.Info>
        var geometries: WeakAttribute<[ViewGeometry]>
        var environment: WeakAttribute<EnvironmentValues>
    }

    private var stacks: [Stack] = []

    package init() {}

    func append(info: Attribute<DynamicContainer.Info>, geometries: Attribute<[ViewGeometry]>, environment: Attribute<EnvironmentValues>) {
        stacks.removeAll { $0.info.attribute == nil }
        guard !stacks.contains(where: { $0.info.attribute == info }) else { return }
        stacks.append(Stack(info: WeakAttribute(info), geometries: WeakAttribute(geometries), environment: WeakAttribute(environment)))
    }

    /// Scrolls every scroll view around the first view with `id` to show it.
    package func scrollTo<ID>(_ id: ID, anchor: UnitPoint?) where ID: Hashable {
        for stack in stacks {
            guard let info = stack.info.wrappedValue,
                  let index = info.firstViewIndex(withID: id),
                  let geometries = stack.geometries.wrappedValue, index < geometries.count,
                  var host = stack.environment.wrappedValue?.scrollHost
            else { continue }
            let frame = geometries[index].frame
            while true {
                if let origin = host.origin?.wrappedValue {
                    host.scroll(to: frame.offsetBy(dx: -origin.x, dy: -origin.y), anchor: anchor)
                }
                guard let parent = host.parent else { return }
                host = parent
            }
        }
    }
}

extension DynamicContainer.Info {
    /// Where the first view with `id`, its own or one that a list has laid out again, is among the container's.
    fileprivate func firstViewIndex<ID>(withID id: ID) -> Int? where ID: Hashable {
        for item in items where item.phase != .didDisappear {
            let itemID = item.for(DynamicLayoutViewAdaptor.self).item.id
            guard itemID.containsID(id) || itemID.explicitID(for: Subview.ID.self)?.base.containsID(id) == true else { continue }
            return Int(item.precedingViewCount)
        }
        return nil
    }
}

private struct ScrollIDRegistryInput: ViewInput {
    static var defaultValue: OptionalAttribute<ScrollIDRegistry> { .init() }
}

extension _ViewInputs {
    var scrollIDRegistry: OptionalAttribute<ScrollIDRegistry> {
        get { self[ScrollIDRegistryInput.self] }
        set { self[ScrollIDRegistryInput.self] = newValue }
    }
}

/// Has the stacks in the content tell `registry` of their views.
package struct ScrollIDScope: MultiViewModifier, PrimitiveViewModifier {
    var registry: ScrollIDRegistry

    package init(registry: ScrollIDRegistry) { self.registry = registry }

    nonisolated package static func _makeView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var inputs = inputs
        inputs.scrollIDRegistry = OptionalAttribute(modifier.value[offset: { .of(&$0.registry) }])
        return body(_Graph(), inputs)
    }
}
