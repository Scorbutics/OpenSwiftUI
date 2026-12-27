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

    /// The axes it scrolls along.
    package var axes: Axis.Set = []

    /// What it shows of the window, in the window: under the bars it touches too.
    package var viewport: CGRect = .zero {
        didSet { if viewport != oldValue { for window in lazyWindows { window.look?() } } }
    }

    /// Whether it begins at its content's end: then all of it is made.
    package var beginsAtEnd = false

    private struct WeakWindow { weak var window: LazyWindow? }
    private var windows: [WeakWindow] = []

    /// The lazy containers in it.
    package var lazyWindows: [LazyWindow] { windows.compactMap(\.window) }

    package func add(_ window: LazyWindow) {
        guard !windows.contains(where: { $0.window === window }) else { return }
        windows.removeAll { $0.window == nil }
        windows.append(WeakWindow(window: window))
    }

    /// The scroll view, this one or the first around it, that scrolls along `axis`.
    package func along(_ axis: Axis) -> ScrollHost? {
        axes.contains(axis == .vertical ? .vertical : .horizontal) ? self : parent?.along(axis)
    }

    /// Moves the content so that a rectangle in its coordinates is where the anchor has it, just in view without one:
    /// false while the scroll view has no size to show it in.
    package var show: ((CGRect, UnitPoint?) -> Bool)?

    /// Moves the content to a place of its own, as `show` does.
    package var move: ((ScrollPlace) -> Bool)?

    /// What it was asked to show before it had one.
    private var waiting: (() -> Void)?

    package func scroll(to rect: CGRect, anchor: UnitPoint?) {
        waiting = show?(rect, anchor) == true ? nil : { [weak self] in self?.scroll(to: rect, anchor: anchor) }
    }

    package func scroll(to place: ScrollPlace) {
        // The end is where the last view is: they are made first.
        let partial = lazyWindows.filter(\.isPartial)
        if place == .edge(.bottom) || place == .edge(.trailing), !partial.isEmpty {
            waiting = { [weak self] in self?.scroll(to: place) }
            for window in partial { window.make?(.max) }
            return
        }
        waiting = move?(place) == true ? nil : { [weak self] in self?.scroll(to: place) }
    }

    package func showWaiting() { waiting?() }
}

/// A place a scroll view can be asked for that is no view's.
package enum ScrollPlace: Hashable, Sendable {
    case edge(Edge)
    /// Offsets of the content; an axis without one stays.
    case offset(x: CGFloat?, y: CGFloat?)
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

    /// What was asked for before it was made.
    private var waiting: (() -> Void)?

    /// The one around, which knows this one's views too.
    fileprivate weak var outer: ScrollIDRegistry?

    package init() {}

    func append(info: Attribute<DynamicContainer.Info>, geometries: Attribute<[ViewGeometry]>, environment: Attribute<EnvironmentValues>) {
        outer?.append(info: info, geometries: geometries, environment: environment)
        stacks.removeAll { $0.info.attribute == nil }
        guard !stacks.contains(where: { $0.info.attribute == info }) else { return }
        stacks.append(Stack(info: WeakAttribute(info), geometries: WeakAttribute(geometries), environment: WeakAttribute(environment)))
    }

    /// A lazy container in one of its scroll views has made more views.
    package func showWaiting() {
        outer?.showWaiting()
        guard let waiting else { return }
        self.waiting = nil
        waiting()
    }

    /// The lazy containers that have not made all their views.
    private var partialWindows: [LazyWindow] {
        var windows: [LazyWindow] = []
        for stack in stacks {
            var host = stack.environment.wrappedValue?.scrollHost
            while let here = host {
                for window in here.lazyWindows where window.isPartial && !windows.contains(where: { $0 === window }) { windows.append(window) }
                host = here.parent
            }
        }
        return windows
    }

    /// Has the view with `id` made, if a lazy container could: as far as it, or all there is where it is not known to be.
    private func makeView<ID>(withID id: ID) -> Bool where ID: Hashable {
        let windows = partialWindows
        for window in windows {
            guard let offset = window.find?(id) ?? window.list.wrappedValue?.firstOffset(forID: id, style: .init()), offset >= window.made
            else { continue }
            window.make?(offset + 1)
            return true
        }
        for window in windows { window.make?(.max) }
        return !windows.isEmpty
    }

    /// Scrolls every scroll view around the first view with `id` to show it.
    /// Whether there is one.
    @discardableResult
    package func scrollTo<ID>(_ id: ID, anchor: UnitPoint?) -> Bool where ID: Hashable {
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
                guard let parent = host.parent else { return true }
                host = parent
            }
        }
        guard makeView(withID: id) else { return false }
        waiting = { [weak self] in _ = self?.scrollTo(id, anchor: anchor) }
        return true
    }

    /// The scroll targets in `host` (the views of a layout marked as one), with what `id` makes of their identities and
    /// where they are in its content.
    package func targets<ID>(in host: ScrollHost, id: (_ViewList_ID) -> ID?) -> [(id: ID, frame: CGRect)] {
        for stack in stacks {
            guard let environment = stack.environment.wrappedValue, environment.isScrollTargetLayout, environment.scrollHost === host,
                  let info = stack.info.wrappedValue, let geometries = stack.geometries.wrappedValue,
                  let origin = host.origin?.wrappedValue
            else { continue }
            var found: [(ID, CGRect)] = []
            for item in info.items where item.phase != .didDisappear {
                let index = Int(item.precedingViewCount)
                guard index < geometries.count else { continue }
                let itemID = item.for(DynamicLayoutViewAdaptor.self).item.id
                guard let id = id(itemID) else { continue }
                found.append((id, geometries[index].frame.offsetBy(dx: -origin.x, dy: -origin.y)))
            }
            if !found.isEmpty { return found }
        }
        return []
    }
}

private struct ScrollTargetLayoutKey: EnvironmentKey {
    static var defaultValue: Bool { false }
}

extension EnvironmentValues {
    /// Whether the layouts here are a scroll view's targets.
    package var isScrollTargetLayout: Bool {
        get { self[ScrollTargetLayoutKey.self] }
        set { self[ScrollTargetLayoutKey.self] = newValue }
    }
}

extension DynamicContainer.Info {
    /// Where the first view with `id`, its own or one that a list has laid out again, is among the container's.
    fileprivate func firstViewIndex<ID>(withID id: ID) -> Int? where ID: Hashable {
        for item in items where item.phase != .didDisappear {
            let itemID = item.for(DynamicLayoutViewAdaptor.self).item.id
            guard itemID.containsAnyID(id) || itemID.explicitID(for: Subview.ID.self)?.base.containsAnyID(id) == true else { continue }
            return Int(item.precedingViewCount)
        }
        return nil
    }
}

extension SubviewsCollection {
    /// Where the first of the views with `id` is among them, none of them made for it.
    package func firstOffset(withID id: any Hashable) -> Int? {
        func contains<ID: Hashable>(_ id: ID) -> Int? { firstIndex { $0.id.base.containsAnyID(id) }.map { $0 - startIndex } }
        return contains(id)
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
        inputs.scrollIDRegistry = OptionalAttribute(Attribute(NestedRegistry(
            registry: modifier.value[offset: { .of(&$0.registry) }], outer: inputs.scrollIDRegistry
        )))
        return body(_Graph(), inputs)
    }
}

/// A registry that has told of itself to the one around.
private struct NestedRegistry: Rule {
    @Attribute var registry: ScrollIDRegistry
    @OptionalAttribute var outer: ScrollIDRegistry?

    init(registry: Attribute<ScrollIDRegistry>, outer: OptionalAttribute<ScrollIDRegistry>) {
        _registry = registry
        _outer = outer
    }

    var value: ScrollIDRegistry {
        registry.outer = outer
        return registry
    }
}

extension _ViewList_ID {
    /// `containsID`, for an identity whose type is known only by its value too.
    fileprivate func containsAnyID<ID>(_ id: ID) -> Bool where ID: Hashable {
        guard let any = id as? AnyHashable, let base = any.base as? any Hashable else { return containsID(id) }
        return containsID(id) || contains(base)
    }

    private func contains<ID>(_ id: ID) -> Bool where ID: Hashable { containsID(id) }
}
