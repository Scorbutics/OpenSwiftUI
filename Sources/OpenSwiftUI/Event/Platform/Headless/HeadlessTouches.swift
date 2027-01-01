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

    /// How wide a finger is: it takes what is up to some 14 points beside it, less at a corner, the nearest of two (motu's
    /// Edges, Outrigger's ios-apps run 53058942288: 16 views and distances, all but a shadowed one's further reach).
    private static var fingerRadius: CGFloat { 24 }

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
            radius: Self.fingerRadius,
            force: 0,
            maximumPossibleForce: 0,
            modifiers: [],
            altitude: .zero,
            azimuth: .zero,
            touchType: .direct
        )
        if phase == .began || phase == .moved {
            ScrollDragHold.finger(put: phase == .began, x: Double(location.x), y: Double(location.y), at: event.timestamp.seconds)
        }
        guard let tracer = host.frameTracer else {
            return host.send(event, finger: id)
        }
        // Input the next frame counts.
        return tracer.input { host.send(event, finger: id) }
    }

    /// The renderer's clock: where ``touch(_:id:at:time:)`` events are placed when no time is given.
    public var currentTime: Double {
        host.currentTimestamp.seconds
    }
}
#endif
