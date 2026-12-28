//
//  SequenceGesture.swift
//  OpenSwiftUICore
//
//  Written from the public interface and documentation of SwiftUI (MIT).
//  Status: the second gesture is given the events that come once the first has ended.
//

import OpenAttributeGraphShims

@available(OpenSwiftUI_v1_0, *)
extension Gesture {
    /// Sequences a gesture with another one to create a new gesture, which results in the second gesture only
    /// receiving events after the first gesture succeeds.
    @inlinable
    @MainActor
    @preconcurrency
    public func sequenced<Other>(before other: Other) -> SequenceGesture<Self, Other> where Other: Gesture {
        SequenceGesture(self, other)
    }
}

/// A gesture that's a sequence of two gestures.
@available(OpenSwiftUI_v1_0, *)
@frozen
public struct SequenceGesture<First, Second>: PrimitiveGesture, Gesture where First: Gesture, Second: Gesture {
    /// The value of a sequence gesture that helps to detect whether the first gesture succeeded, so the second
    /// gesture can start.
    @frozen
    public enum Value {
        /// The first gesture hasn't ended.
        case first(First.Value)

        /// The first gesture has ended.
        case second(First.Value, Second.Value?)
    }

    /// The first gesture in a sequence of two gestures.
    public var first: First

    /// The second gesture in a sequence of two gestures.
    public var second: Second

    /// Creates a sequence gesture with two gestures.
    @inlinable
    public init(_ first: First, _ second: Second) {
        (self.first, self.second) = (first, second)
    }

    nonisolated public static func _makeGesture(
        gesture: _GraphValue<Self>,
        inputs: _GestureInputs
    ) -> _GestureOutputs<Value> {
        let outputs1 = First.makeDebuggableGesture(
            gesture: gesture[offset: { .of(&$0.first) }],
            inputs: inputs
        )
        var inputs2 = inputs
        inputs2.events = Attribute(SequenceEvents(phase: outputs1.phase, events: inputs.events))
        // It joins a finger that is down already.
        inputs2.options.insert(.allowsIncompleteEventSequences)
        let outputs2 = Second.makeDebuggableGesture(
            gesture: gesture[offset: { .of(&$0.second) }],
            inputs: inputs2
        )
        let phase = Attribute(SequencePhase<First, Second>(phase1: outputs1.phase, phase2: outputs2.phase))
        var outputs = _GestureOutputs(phase: phase)
        outputs.wrapDebugOutputs(
            Self.self,
            kind: .combiner,
            inputs: inputs,
            combiningOutputs: (outputs1, outputs2)
        )
        for key in inputs.preferences.keys {
            func project<K>(_ key: K.Type) where K: PreferenceKey {
                outputs[anyKey: key] = Attribute(SequencePreference<First.Value, K>(
                    value1: .init(base: AnyOptionalAttribute(outputs1[anyKey: key])),
                    value2: .init(base: AnyOptionalAttribute(outputs2[anyKey: key])),
                    phase1: outputs1.phase
                )).identifier
            }
            project(key)
        }
        return outputs
    }
}

@available(OpenSwiftUI_v1_0, *)
extension SequenceGesture.Value: Sendable where First.Value: Sendable, Second.Value: Sendable {}

@available(*, unavailable)
extension SequenceGesture: Sendable {}

@available(OpenSwiftUI_v1_0, *)
extension SequenceGesture: PrimitiveDebuggableGesture {}

@available(OpenSwiftUI_v1_0, *)
extension SequenceGesture.Value: Equatable where First.Value: Equatable, Second.Value: Equatable {}

/// The events of the second gesture: none before the first has ended. A finger that is down already begins there.
private struct SequenceEvents<V>: Rule {
    @Attribute var phase: GesturePhase<V>
    @Attribute var events: [EventID: any EventType]

    var value: [EventID: any EventType] {
        guard case .ended = phase else { return [:] }
        // The finger is the second gesture's from here on, not the scroll view's around them (motu's Holds, run 52205564267).
        ScrollDragHold.isHeld = true
        return events
    }
}

private struct SequencePhase<First, Second>: Rule where First: Gesture, Second: Gesture {
    @Attribute var phase1: GesturePhase<First.Value>
    @Attribute var phase2: GesturePhase<Second.Value>

    typealias Value = GesturePhase<SequenceGesture<First, Second>.Value>

    var value: Value {
        switch phase1 {
        case let .possible(value): return .possible(value.map { .first($0) })
        case let .active(value): return .active(.first(value))
        case .failed: return .failed
        case let .ended(first):
            switch phase2 {
            case let .possible(value): return .active(.second(first, value))
            case let .active(value): return .active(.second(first, value))
            case let .ended(value): return .ended(.second(first, value))
            case .failed: return .failed
            }
        }
    }
}

private struct SequencePreference<V, Key>: Rule where Key: PreferenceKey {
    @OptionalAttribute var value1: Key.Value?
    @OptionalAttribute var value2: Key.Value?
    @Attribute var phase1: GesturePhase<V>

    var value: Key.Value {
        if case .ended = phase1 { return value2 ?? Key.defaultValue }
        return value1 ?? Key.defaultValue
    }
}
