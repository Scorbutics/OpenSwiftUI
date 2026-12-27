//
//  ScrollPositionModifiers.swift
//  OpenSwiftUI
//
//  Written from the public interface and documentation of SwiftUI (MIT).
//  A scroll view's position, both ways: what the app asks for moves it, and where the person scrolls it is told. The view
//  told is one of the layout marked `scrollTargetLayout()`: the first still in sight, or the one whose anchor is nearest
//  the scroll view's. Unverified against the oracle: which of two half-shown views iOS names.

public import OpenCoreGraphicsShims
@_spi(ForOpenSwiftUIOnly)
public import OpenSwiftUICore

/// The first scroll view inside a position's modifier, as it is told to it.
final class ScrollPositionLink {
    weak var host: ScrollHost?
    let registry = ScrollIDRegistry()
    /// The content's size has changed: told by the scroll view, whose state does not follow what it lays out.
    var contentResized: ((ScrollState) -> Void)?
    /// What could not be done yet.
    private var waiting: (() -> Bool)?

    func perform(_ move: @escaping () -> Bool) {
        waiting = move() ? nil : move
    }

    func retry() { if let waiting { perform(waiting) } }

    /// The view it was last scrolled to, by the app or the person.
    var kept: AnyHashable?

    /// Shows the target with `id` again where a change of the content has moved it out of `visible`, as `scrollPosition(id:)`
    /// is documented to: what comes before the pages of a calendar moves the one shown away. A lazy container may not even
    /// have it any more. One that never showed is not looked for. Once told nothing (`id` nil) it stays with the last (motu's Ninths, ios-apps
    /// run 52140002974: week 10 after "nothing shown" and two more weeks before it).
    func keep<ID: Hashable>(_ id: ID?, in visible: CGRect, anchor: UnitPoint?) {
        guard let host, let id = id ?? kept?.base as? ID else { return }
        let targets: [(id: ID, frame: CGRect)] = registry.targets(in: host) { $0.explicitID(for: ID.self) }
        if let frame = targets.first(where: { $0.id == id })?.frame, frame.insetBy(dx: 0.5, dy: 0.5).intersects(visible) { return }
        guard kept == AnyHashable(id) else { return }
        if !registry.scrollTo(id, anchor: anchor) { kept = nil }
    }

    /// The target at `anchor` in `visible`.
    func target<ID>(in visible: CGRect, anchor: UnitPoint?, id: (_ViewList_ID) -> ID?) -> ID? {
        guard let host else { return nil }
        let targets: [(id: ID, frame: CGRect)] = registry.targets(in: host, id: id)
        guard let anchor else {
            let first = targets.first { (_, frame) in frame.maxX > visible.minX + 0.5 && frame.maxY > visible.minY + 0.5 }
            return (first ?? targets.last)?.id
        }
        func place(_ rect: CGRect) -> CGPoint { CGPoint(x: rect.minX + anchor.x * rect.width, y: rect.minY + anchor.y * rect.height) }
        let aim = place(visible)
        func distance(_ frame: CGRect) -> CGFloat {
            let dx = place(frame).x - aim.x, dy = place(frame).y - aim.y
            return dx * dx + dy * dy
        }
        return targets.min { distance($0.frame) < distance($1.frame) }?.id
    }
}

private struct ScrollPositionLinkKey: EnvironmentKey {
    static var defaultValue: ScrollPositionLink? { nil }
}

extension EnvironmentValues {
    var scrollPositionLink: ScrollPositionLink? {
        get { self[ScrollPositionLinkKey.self] }
        set { self[ScrollPositionLinkKey.self] = newValue }
    }
}

/// What a position hears of the scroll view.
private struct ScrollSighting: Equatable {
    var visible: CGRect
    /// Moved by the person: what the app asks for moves it at rest, or animating.
    var isByPerson: Bool

    init(_ state: ScrollState) {
        let geometry = state.geometry, insets = geometry.contentInsets
        visible = CGRect(
            x: geometry.contentOffset.x + insets.leading, y: geometry.contentOffset.y + insets.top,
            width: geometry.containerSize.width - insets.leading - insets.trailing,
            height: geometry.containerSize.height - insets.top - insets.bottom
        )
        isByPerson = switch state.phase { case .tracking, .interacting, .decelerating: true; case .idle, .animating: false }
    }
}

private struct ScrollPositionTracker: ViewModifier {
    /// The person has scrolled to what shows here.
    var scrolled: (ScrollPositionLink, CGRect) -> Void
    /// The content's size has changed.
    var resized: (ScrollPositionLink, CGRect) -> Void
    var link: ScrollPositionLink

    func body(content: Content) -> some View {
        link.contentResized = { [link] state in
            let sighting = ScrollSighting(state)
            if !sighting.isByPerson { resized(link, sighting.visible) }
        }
        return content
            .environment(\.scrollPositionLink, link)
            .modifier(ScrollIDScope(registry: link.registry))
            .modifier(ScrollStateReader(of: ScrollSighting.init, action: { old, new, _ in
                link.retry()
                guard old.visible.origin != new.visible.origin, old.isByPerson || new.isByPerson else { return }
                scrolled(link, new.visible)
            }))
    }
}

private struct ScrollPositionID<ID: Hashable>: ViewModifier {
    @Binding var id: ID?
    var anchor: UnitPoint?

    @State private var link = ScrollPositionLink()
    /// What the binding was last told.
    @State private var told: ID?

    func body(content: Content) -> some View {
        content
            .modifier(ScrollPositionTracker(scrolled: { link, visible in
                let shown = link.target(in: visible, anchor: anchor) { $0.explicitID(for: ID.self) }
                guard let shown, shown != id else { return }
                told = shown
                link.kept = AnyHashable(shown)
                id = shown
            }, resized: { link, visible in link.keep(id, in: visible, anchor: anchor) }, link: link))
            .onChange(of: id, initial: true) { _, new in
                guard let new, new != told else { return }
                told = new
                link.perform { [link] in
                    guard link.registry.scrollTo(new, anchor: anchor) else { return false }
                    link.kept = AnyHashable(new)
                    return true
                }
            }
    }
}

private struct ScrollPositionValue: ViewModifier {
    @Binding var position: ScrollPosition
    var anchor: UnitPoint?

    @State private var link = ScrollPositionLink()

    func body(content: Content) -> some View {
        content
            .modifier(ScrollPositionTracker(scrolled: { link, visible in
                let shown = link.target(in: visible, anchor: anchor) { position.id(of: $0) }
                var moved = position
                moved.scrolled(to: shown)
                if moved != position { position = moved }
            }, resized: { _, _ in if position.edge != nil { ask() } }, link: link))
            .onChange(of: position.serial, initial: true) { ask() }
    }

    private func ask() {
        switch position.request {
        case .none: break
        case let .place(place):
            link.perform { [link] in
                guard let host = link.host else { return false }
                host.scroll(to: place)
                return true
            }
        case let .view(id, asked):
            link.perform { [link] in link.registry.scrollTo(id.base, anchor: asked ?? anchor) }
        }
    }
}

@available(OpenSwiftUI_v5_0, *)
extension View {
    /// Associates a binding to be updated when a scroll view within this view scrolls.
    nonisolated public func scrollPosition(id: Binding<(some Hashable)?>, anchor: UnitPoint? = nil) -> some View {
        modifier(ScrollPositionID(id: id, anchor: anchor))
    }
}

@available(OpenSwiftUI_v6_0, *)
extension View {
    /// Associates a binding to a scroll position with a scroll view within this view.
    nonisolated public func scrollPosition(_ position: Binding<ScrollPosition>, anchor: UnitPoint? = nil) -> some View {
        modifier(ScrollPositionValue(position: position, anchor: anchor))
    }
}
