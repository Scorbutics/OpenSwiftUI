//
//  ScrollDrag.swift
//  OpenSwiftUICore
//
//  Written from the public behaviour of SwiftUI (MIT): iOS scrolls with a recognizer of its own, which a long press that
//  has had its time comes before. Here one graph recognizes both.

import OpenAttributeGraphShims

extension Gesture {
    /// The drag that scrolls a scroll view: a long press of its content does not wait for it to fail. The finger may scroll
    /// after it, unless another gesture goes on from there: then it fails. So does one that begins as `isTaken` says it does
    /// not scroll: across the scroll view, whose content or container may scroll that way.
    package func scrollsContent(if isTaken: @escaping (Value) -> Bool = { _ in true }) -> some Gesture<Value> {
        modifier(ScrollDrag(isTaken: isTaken)).category(.scroll, includeChildren: false)
    }
}

package struct ScrollDrag<Value>: GestureModifier {
    package typealias BodyValue = Value

    var isTaken: (Value) -> Bool

    package static func _makeGesture(
        modifier: _GraphValue<Self>,
        inputs: _GestureInputs,
        body: (_GestureInputs) -> _GestureOutputs<Value>
    ) -> _GestureOutputs<Value> {
        let outputs = body(inputs)
        return outputs.withPhase(Attribute(Phase(modifier: modifier.value, phase: outputs.phase, resetSeed: inputs.resetSeed, lastResetSeed: .zero)))
    }

    private struct Phase: ResettableGestureRule {
        @Attribute var modifier: ScrollDrag
        @Attribute var phase: GesturePhase<Self.PhaseValue>
        @Attribute var resetSeed: UInt32
        var lastResetSeed: UInt32
        var isRefused = false

        typealias PhaseValue = ScrollDrag.Value
        typealias Value = GesturePhase<PhaseValue>

        mutating func resetPhase() {
            ScrollDragHold.isHeld = false
            isRefused = false
        }

        mutating func updateValue() {
            // The first finger of a host resets nothing.
            if !hasValue { resetPhase() }
            guard resetIfNeeded() else { return }
            let next = phase
            // One that scrolls already goes on.
            let isScrolling = hasValue && value.isActive
            if !isScrolling, case let .active(first) = next, !modifier.isTaken(first) { isRefused = true }
            value = isRefused || ScrollDragHold.isHeld && !isScrolling ? .failed : next
        }
    }
}

/// Whether the content keeps the finger, until the next: there is one at a time.
package enum ScrollDragHold {
    nonisolated(unsafe) package static var isHeld = false

    /// Whether the finger rested where it was put before it moved. iOS then scrolls once it has gone 10 points, and from
    /// there; a finger that moves at once takes the content with it whole (motu's ScrollMotionProbe).
    nonisolated(unsafe) package static var hasRested = false
    nonisolated(unsafe) private static var put: (time: Double, x: Double, y: Double)?

    /// How long a scroll view waits before a finger is its content's.
    private static let rest = 0.15
    /// How far a finger that rested goes before it scrolls.
    private static let slack = 10.0

    package static func finger(put isPut: Bool, x: Double, y: Double, at time: Double) {
        if isPut {
            put = (time, x, y)
            hasRested = false
        } else if let from = put, from.x != x || from.y != y {
            hasRested = time - from.time > rest
            put = nil
        }
    }

    /// How far the content follows a finger that has gone `distance`.
    package static func followed(_ distance: Double) -> Double {
        guard hasRested else { return distance }
        return distance < 0 ? min(distance + slack, 0) : max(distance - slack, 0)
    }
}
