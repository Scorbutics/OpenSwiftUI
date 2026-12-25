//
//  DragSession.swift
//  OpenSwiftUI
//
//  Written from the public interface and documentation of SwiftUI (MIT).
//  Status: a drag inside the app, held for half a second and let go over a view that takes what it carries. The item
//  is not drawn under the finger, and nothing comes from another app.
//

public import Foundation
public import OpenSwiftUICore

/// What a drag carries: the item providers of the module that declares them, each with its types.
@_spi(Headless)
public struct DragItem {
    public var provider: AnyObject
    public var types: [String]

    public init(provider: AnyObject, types: [String]) {
        self.provider = provider
        self.types = types
    }
}

/// A view a drag may be let go over.
final class DropTarget {
    var frame: CGRect = .null
    var types: [String] = []
    var validate: (DropInfo) -> Bool = { _ in true }
    var entered: (DropInfo) -> Void = { _ in }
    var updated: (DropInfo) -> DropProposal? = { _ in nil }
    var exited: (DropInfo) -> Void = { _ in }
    var perform: (DropInfo) -> Bool = { _ in false }

    private struct Weak { weak var target: DropTarget? }
    nonisolated(unsafe) private static var all: [Weak] = []

    init() { Self.all.append(Weak(target: self)) }

    /// The one under a point that takes an item: of several, the innermost.
    static func under(_ point: CGPoint, taking items: [DragItem]) -> DropTarget? {
        all.removeAll { $0.target == nil }
        return all.compactMap(\.target)
            .filter { target in
                target.frame.contains(point) && items.contains { !Set($0.types).isDisjoint(with: target.types) }
            }
            .min { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }
    }

    func info(_ point: CGPoint, _ items: [DragItem]) -> DropInfo {
        DropInfo(location: CGPoint(x: point.x - frame.minX, y: point.y - frame.minY), items: items)
    }
}

/// The drag of a finger, from its lift to where it is let go.
private final class DragSession {
    var items: [DragItem] = []
    private var target: DropTarget?
    private var isTaken = false

    func move(to point: CGPoint) {
        guard !items.isEmpty else { return }
        let now = DropTarget.under(point, taking: items)
        if now !== target {
            if let target, isTaken { target.exited(target.info(point, items)) }
            target = now
            isTaken = now.map { $0.validate($0.info(point, items)) } ?? false
            if let now, isTaken { now.entered(now.info(point, items)) }
        }
        if let target, isTaken { _ = target.updated(target.info(point, items)) }
    }

    func end(at point: CGPoint) {
        move(to: point)
        if let target, isTaken {
            let info = target.info(point, items)
            let proposal = target.updated(info)
            if proposal?.operation != .forbidden, proposal?.operation != .cancel { _ = target.perform(info) }
        }
        (items, target, isTaken) = ([], nil, false)
    }
}

private struct DragSource: ViewModifier {
    let items: () -> [DragItem]
    @State private var session = DragSession()

    func body(content: Content) -> some View {
        content.simultaneousGesture(
            LongPressGesture(minimumDuration: 0.5)
                .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .global))
                .onChanged { value in
                    guard case let .second(_, drag) = value else { return }
                    if session.items.isEmpty { session.items = items() }
                    if let drag { session.move(to: drag.location) }
                }
                .onEnded { value in
                    guard case let .second(_, drag?) = value else { return }
                    session.end(at: drag.location)
                }
        )
    }
}

private struct DropDestination: ViewModifier {
    let configure: (DropTarget) -> Void
    @State private var target = DropTarget()

    func body(content: Content) -> some View {
        configure(target)
        return content.onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { target.frame = $0 }
    }
}

extension View {
    /// Lets a finger held on this view drag `items`, asked for as it is lifted.
    @_spi(Headless)
    nonisolated public func dragSource(_ items: @escaping () -> [DragItem]) -> some View { modifier(DragSource(items: items)) }

    /// Takes drags of these types.
    @_spi(Headless)
    nonisolated public func dropDestination(types: [String], delegate: any DropDelegate) -> some View {
        modifier(DropDestination { target in
            MainActor.assumeIsolated {
                target.types = types
                target.validate = { info in MainActor.assumeIsolated { delegate.validateDrop(info: info) } }
                target.entered = { info in MainActor.assumeIsolated { delegate.dropEntered(info: info) } }
                target.updated = { info in MainActor.assumeIsolated { delegate.dropUpdated(info: info) } }
                target.exited = { info in MainActor.assumeIsolated { delegate.dropExited(info: info) } }
                target.perform = { info in MainActor.assumeIsolated { delegate.performDrop(info: info) } }
            }
        })
    }

    /// Takes drags of these types with a closure, as `isTargeted` is told while one is over it.
    @_spi(Headless)
    nonisolated public func dropDestination(types: [String], isTargeted: @escaping (Bool) -> Void, perform: @escaping ([DragItem], CGPoint) -> Bool) -> some View {
        modifier(DropDestination { target in
            target.types = types
            target.entered = { _ in isTargeted(true) }
            target.exited = { _ in isTargeted(false) }
            target.perform = { info in
                isTargeted(false)
                return perform(info.items(of: types), info.location)
            }
        })
    }
}

// MARK: - Rows

struct OnInsertTraitKey: _ViewTraitKey {
    struct Action {
        var types: [String]
        var perform: (Int, [DragItem]) -> Void
    }

    static var defaultValue: Action? { nil }
}

extension DynamicViewContent {
    /// Sets the insert action for the dynamic view: a drag let go on the upper half of a row goes before it.
    @_spi(Headless)
    nonisolated public func insertDestination(types: [String], perform: @escaping (Int, [DragItem]) -> Void) -> some DynamicViewContent {
        modifier(_TraitWritingModifier<OnInsertTraitKey>(value: OnInsertTraitKey.Action(types: types, perform: perform)))
    }
}

/// A row of dynamic content that takes insertions.
struct RowInsertion: ViewModifier {
    let action: OnInsertTraitKey.Action?
    let offset: Int?

    @State private var height: CGFloat = 0

    func body(content: Content) -> some View {
        if let action, let offset {
            content
                .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { height = $0 }
                .dropDestination(types: action.types, isTargeted: { _ in }) { items, point in
                    action.perform(point.y < height / 2 ? offset : offset + 1, items)
                    return true
                }
        } else {
            content
        }
    }
}
