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
    /// What could not be done yet.
    private var waiting: (() -> Bool)?

    func perform(_ move: @escaping () -> Bool) {
        waiting = move() ? nil : move
    }

    func retry() { if let waiting { perform(waiting) } }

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
    var content: CGSize
    /// Moved by the person: what the app asks for moves it at rest, or animating.
    var isByPerson: Bool

    init(_ state: ScrollState) {
        let geometry = state.geometry, insets = geometry.contentInsets
        visible = CGRect(
            x: geometry.contentOffset.x + insets.leading, y: geometry.contentOffset.y + insets.top,
            width: geometry.containerSize.width - insets.leading - insets.trailing,
            height: geometry.containerSize.height - insets.top - insets.bottom
        )
        content = geometry.contentSize
        isByPerson = switch state.phase { case .tracking, .interacting, .decelerating: true; case .idle, .animating: false }
    }
}

private struct ScrollPositionTracker: ViewModifier {
    /// The person has scrolled to what shows here.
    var scrolled: (ScrollPositionLink, CGRect) -> Void
    /// The content's size has changed.
    var resized: (ScrollPositionLink) -> Void
    var link: ScrollPositionLink

    func body(content: Content) -> some View {
        content
            .environment(\.scrollPositionLink, link)
            .modifier(ScrollIDScope(registry: link.registry))
            .modifier(ScrollStateReader(of: ScrollSighting.init, action: { old, new, _ in
                if old.content != new.content { resized(link) }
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
                id = shown
            }, resized: { _ in }, link: link))
            .onChange(of: id, initial: true) { _, new in
                guard let new, new != told else { return }
                told = new
                link.perform { [link] in link.registry.scrollTo(new, anchor: anchor) }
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
            }, resized: { _ in if position.edge != nil { ask() } }, link: link))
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
