//
//  GestureDependency.swift
//  OpenSwiftUICore
//
//  Audited for 6.5.4
//  Status: Complete
//  ID: 8687835E41FEE17B108D67665C1D2D0B (SwiftUICore)

import OpenAttributeGraphShims

// MARK: - GestureDependency

package enum GestureDependency {
    case none
    case pausedWhileActive
    case pausedUntilFailed
    case failIfActive
    /// A finger that has waited is the view's, though the scroll view around it might still have scrolled.
    case pausedUntilFailedOrHeld
}

extension Gesture {
    package func dependency(_ dependency: GestureDependency) -> some Gesture<Value> {
        modifier(DependentGesture(dependency: dependency))
    }
}

private struct DependentGesture<V>: GestureModifier {
    typealias Value = V

    typealias BodyValue = V

    var dependency: GestureDependency

    nonisolated static func _makeGesture(
        modifier: _GraphValue<Self>,
        inputs: _GestureInputs,
        body: (_GestureInputs) -> _GestureOutputs<Value>
    ) -> _GestureOutputs<Value> {
        var outputs = body(inputs)
        outputs.phase = Attribute(DependentPhase(
            modifier: modifier.value,
            phase: outputs.phase,
            inheritedPhase: inputs.inheritedPhase
        ))
        if inputs.preferences.contains(GestureDependency.Key.self) {
            outputs.preferences[GestureDependency.Key.self] = modifier.value.dependency
        }
        return outputs
    }
}

extension GestureDependency {
    struct Key: PreferenceKey {
        static var defaultValue: GestureDependency { .none }

        static func reduce(value: inout GestureDependency, nextValue: () -> GestureDependency) {
            let nextValue = nextValue()
            let dict: [GestureDependency: Int] = [
                .none: 0,
                .pausedWhileActive: 1,
                .pausedUntilFailed: 2,
                .pausedUntilFailedOrHeld: 2,
                .failIfActive: 3
            ]
            value = dict[value]! < dict[nextValue]! ? value : nextValue
        }
    }
}

private struct DependentPhase<V>: Rule {
    @Attribute var modifier: DependentGesture<V>
    @Attribute var phase: GesturePhase<V>
    @Attribute var inheritedPhase: _GestureInputs.InheritedPhase

    var value: GesturePhase<V> {
        phase.applyingDependency(modifier.dependency, inheritedPhase: inheritedPhase)
    }
}

@_spi(ForOpenSwiftUIOnly)
extension GesturePhase {
    func paused() -> GesturePhase {
        switch self {
        case .possible, .failed: self
        case let .active(wrapped): .possible(wrapped)
        case let .ended(wrapped): .possible(wrapped)
        }
    }

    private func held() -> GesturePhase {
        ScrollDragHold.isHeld = true
        return self
    }

    fileprivate func applyingDependency(_ dependency: GestureDependency, inheritedPhase: _GestureInputs.InheritedPhase) -> GesturePhase {
        switch dependency {
        case .none:
            self
        case .pausedWhileActive:
            if inheritedPhase.contains(.active) {
                paused()
            } else {
                self
            }
        case .pausedUntilFailed:
            if inheritedPhase.contains(.failed) {
                self
            } else {
                paused()
            }
        case .pausedUntilFailedOrHeld:
            if inheritedPhase.contains(.failed) {
                self
            } else if inheritedPhase.contains(.scrollIsPossible), case .ended = self {
                held()
            } else {
                paused()
            }
        case .failIfActive:
            if inheritedPhase.contains(.active) {
                // One graph recognizes them all here, where on iOS each has a recognizer: a long press that is still
                // pressing is active in it, and may fail yet, which leaves the tap around it its turn (iOS taps so:
                // motu's Smalls, run 52091484155, "two"). What it waits for ends, or moves too far for a tap.
                paused()
            } else if inheritedPhase.contains(.failed) {
                self
            } else {
                paused()
            }
        }
    }
}

// MARK: - PreferencesInputs + GestureDependency

extension PreferencesInputs {
    @inline(__always)
    var requiresGestureDependency: Bool {
        get {
            contains(GestureDependency.Key.self)
        }
        set {
            if newValue {
                add(GestureDependency.Key.self)
            } else {
                remove(GestureDependency.Key.self)
            }
        }
    }
}

// MARK: - PreferencesOutputs + GestureDependency

extension PreferencesOutputs {
    @inline(__always)
    var gestureDependency: Attribute<GestureDependency>? {
        get { self[GestureDependency.Key.self] }
        set { self[GestureDependency.Key.self] = newValue }
    }
}
