//
//  ScrollDrag.swift
//  OpenSwiftUICore
//
//  Written from the public behaviour of SwiftUI (MIT): iOS scrolls with a recognizer of its own, which a long press that
//  has had its time comes before. Here one graph recognizes both.

import OpenAttributeGraphShims

extension Gesture {
    /// The drag that scrolls a scroll view: a long press of its content does not wait for it to fail. The finger may scroll
    /// after it, unless another gesture goes on from there: then it fails.
    package func scrollsContent() -> some Gesture<Value> {
        modifier(ScrollDrag()).category(.scroll, includeChildren: false)
    }
}

package struct ScrollDrag<Value>: GestureModifier {
    package typealias BodyValue = Value

    package static func _makeGesture(
        modifier: _GraphValue<Self>,
        inputs: _GestureInputs,
        body: (_GestureInputs) -> _GestureOutputs<Value>
    ) -> _GestureOutputs<Value> {
        let outputs = body(inputs)
        return outputs.withPhase(Attribute(Phase(phase: outputs.phase, resetSeed: inputs.resetSeed, lastResetSeed: .zero)))
    }

    private struct Phase: ResettableGestureRule {
        @Attribute var phase: GesturePhase<Self.PhaseValue>
        @Attribute var resetSeed: UInt32
        var lastResetSeed: UInt32

        typealias PhaseValue = ScrollDrag.Value
        typealias Value = GesturePhase<PhaseValue>

        mutating func resetPhase() { ScrollDragHold.isHeld = false }

        mutating func updateValue() {
            // The first finger of a host resets nothing.
            if !hasValue { resetPhase() }
            guard resetIfNeeded() else { return }
            let next = phase
            // One that scrolls already goes on.
            let isScrolling = hasValue && value.isActive
            value = ScrollDragHold.isHeld && !isScrolling ? .failed : next
        }
    }
}

/// Whether the content keeps the finger, until the next: there is one at a time.
package enum ScrollDragHold {
    nonisolated(unsafe) package static var isHeld = false
}
