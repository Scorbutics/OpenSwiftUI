//
//  HeadlessTouches.swift
//  OpenSwiftUI
//
//  Status: OpenSwiftUI addition. A finger on a headless renderer (_HeadlessRenderer): touch events sent
//  to the gestures under it, as UIKit's gesture recognizer sends a hosting view's touches. With no
//  window there is no UITouch: the caller says where the finger is, and when.

#if !OPENSWIFTUI_SWIFTUI_RENDERER
public import Foundation
@_spi(Headless) @_spi(Private) @_spi(ForOpenSwiftUIOnly) public import OpenSwiftUICore

@_spi(Headless)
extension _HeadlessRenderer {
    /// Where a finger is in its touch: put down, moved, lifted, or taken away by the system.
    public enum TouchPhase: Sendable {
        case began
        case moved
        case ended
        case cancelled
    }

    /// Sends one finger's touch to the view's gestures: `location` in the view's points, `id` naming
    /// the finger across its phases, `time` on the renderer's clock (``renderFrame(after:)`` moves it;
    /// by default the clock as it is now). A gesture that ends on it (a tap, a drag) acts at once; what
    /// it changes is drawn by the next render. Returns whether a gesture took the touch: none ever does
    /// in a renderer made without `touches`.
    @discardableResult
    public func touch(_ phase: TouchPhase, id: Int, at location: CGPoint, time: Double? = nil) -> Bool {
        let eventPhase: EventPhase = switch phase {
        case .began: .began
        case .moved: .active
        case .ended: .ended
        case .cancelled: .failed
        }
        let event = TouchEvent(
            timestamp: time.map { Time(seconds: $0) } ?? host.currentTimestamp,
            phase: eventPhase,
            location: location,
            globalLocation: location,
            radius: 1,
            force: 0,
            maximumPossibleForce: 0,
            modifiers: [],
            altitude: .zero,
            azimuth: .zero,
            touchType: .direct
        )
        // A gesture that waited for another touch may have ended since the last one was lifted.
        if phase == .began { host.touchTracker.resetIfOver(host.eventBindingManager) }
        host.touchTracker.follow(id, isDown: phase == .began || phase == .moved)
        let taken = host.eventBindingManager.send([EventID(type: TouchEvent.self, serial: id): event])
        host.touchTracker.resetIfOver(host.eventBindingManager)
        return !taken.isEmpty
    }

    /// The renderer's clock: where ``touch(_:id:at:time:)`` events are placed when no time is given.
    public var currentTime: Double {
        host.currentTimestamp.seconds
    }
}
#endif
