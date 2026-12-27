//
//  LazyWindow.swift
//  OpenSwiftUICore
//
//  How a lazy container makes its views only as they come near what shows, off UIKit: the layout it stands on is given
//  the first of its views, as many as it is told, and says how many there are; the container (`LazyRows`) asks for more
//  as the last one made comes into the scroll view.
//  Written from the public documentation of SwiftUI (MIT).

package import Foundation
package import OpenAttributeGraphShims

// MARK: - LazyWindow

/// A lazy container, as its scroll view and the readers around know it.
package final class LazyWindow {
    /// The views it could make, made or not.
    fileprivate(set) var list = WeakAttribute<any ViewList>()

    /// Whether the layout left views unmade when it last took them, and how many it took.
    package fileprivate(set) var made = 0
    package fileprivate(set) var isPartial = false

    /// Whether it was last seen as long as all its views would be.
    package var isSettled = false

    /// Has it make this many of its views, all of them with `.max`.
    package var make: ((Int) -> Void)?

    /// Where the view with an identity is among them, for a container whose views are laid out again (a list's).
    package var find: ((any Hashable) -> Int?)?

    /// The scroll view it is in shows something else.
    package var look: (() -> Void)?

    package init() {}
}

/// What a lazy container asks of the layout right in it.
package struct LazyRequest {
    package var limit: Int
    package var window: LazyWindow
}

private struct LazyRequestInput: ViewInput {
    static var defaultValue: OptionalAttribute<LazyRequest> { .init() }
}

extension _ViewInputs {
    /// For the layout made next, which takes it away from what is in it.
    var lazyRequest: OptionalAttribute<LazyRequest> {
        get { self[LazyRequestInput.self] }
        set { self[LazyRequestInput.self] = newValue }
    }
}

/// Has the layout it is put on make only the first views of its content.
package struct LazyLimit: MultiViewModifier, PrimitiveViewModifier {
    var request: LazyRequest

    package init(_ limit: Int, window: LazyWindow) { request = LazyRequest(limit: limit, window: window) }

    nonisolated package static func _makeView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var inputs = inputs
        inputs.lazyRequest = OptionalAttribute(modifier.value[offset: { .of(&$0.request) }])
        return body(_Graph(), inputs)
    }
}

/// How many views were made when `limit` were asked for, and how many there are (estimated while some are not made).
package struct LazyCount: Equatable, Sendable {
    package var limit = 0
    package var made = 0
    package var total = 0

    package init() {}
}

package struct LazyCountKey: PreferenceKey {
    package static var defaultValue: LazyCount { LazyCount() }
    package static func reduce(value: inout LazyCount, nextValue: () -> LazyCount) {}
}

struct LazyCounter: Rule {
    @Attribute var list: any ViewList
    @Attribute var info: DynamicContainer.Info
    @Attribute var request: LazyRequest

    var value: LazyCount {
        _ = info
        let window = request.window
        window.list = WeakAttribute($list)
        var count = LazyCount()
        count.limit = request.limit
        count.made = window.made
        count.total = window.isPartial ? max(list.estimatedCount(style: .init()), window.made + 1) : window.made
        return count
    }
}

extension LazyRequest {
    /// Walks the views of `items` that are asked for.
    func forEach(
        _ items: any ViewList, list: Attribute<any ViewList>, _ body: (_ViewList_Sublist) -> Void
    ) {
        var index = 0, made = 0, isPartial = false
        items.applySublists(from: &index, list: list) { sublist in
            guard made < limit else {
                isPartial = true
                return false
            }
            made += sublist.count
            body(sublist)
            return true
        }
        window.made = made
        window.isPartial = isPartial
    }
}
