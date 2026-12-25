//
//  TwoFingerGestures.swift
//  OpenSwiftUI
//
//  Written from the public interface and documentation of SwiftUI (MIT).
//  Status: a host here has one finger: a gesture of two fails, and leaves the others theirs.
//

public import Foundation
@_spi(ForOpenSwiftUIOnly)
public import OpenSwiftUICore

/// A gesture that recognizes a magnification motion and tracks the amount of magnification.
@available(OpenSwiftUI_v5_0, *)
public struct MagnifyGesture: PrimitiveGesture, Gesture {
    /// The type representing the gesture's value.
    public struct Value: Equatable, Sendable {
        public var time: Date
        public var magnification: CGFloat
        public var velocity: CGFloat
        public var startAnchor: UnitPoint
        public var startLocation: CGPoint
    }

    /// The minimum required delta before the gesture starts.
    public var minimumScaleDelta: CGFloat

    public init(minimumScaleDelta: CGFloat = 0.01) { self.minimumScaleDelta = minimumScaleDelta }

    nonisolated public static func _makeGesture(gesture: _GraphValue<Self>, inputs: _GestureInputs) -> _GestureOutputs<Value> {
        _GestureOutputs(phase: inputs.intern(.failed, id: .failedValue))
    }

    public typealias Body = Never
}

/// A gesture that recognizes a magnification motion, as `MagnifyGesture` was first written.
@available(OpenSwiftUI_v1_0, *)
public struct MagnificationGesture: PrimitiveGesture, Gesture {
    /// The minimum required delta before the gesture starts.
    public var minimumScaleDelta: CGFloat

    public init(minimumScaleDelta: CGFloat = 0.01) { self.minimumScaleDelta = minimumScaleDelta }

    nonisolated public static func _makeGesture(gesture: _GraphValue<Self>, inputs: _GestureInputs) -> _GestureOutputs<CGFloat> {
        _GestureOutputs(phase: inputs.intern(.failed, id: .failedValue))
    }

    public typealias Value = CGFloat
    public typealias Body = Never
}

/// A gesture that recognizes a rotation motion and tracks the angle of the rotation.
@available(OpenSwiftUI_v5_0, *)
public struct RotateGesture: PrimitiveGesture, Gesture {
    /// The type representing the gesture's value.
    public struct Value: Equatable, Sendable {
        public var time: Date
        public var rotation: Angle
        public var velocity: Angle
        public var startAnchor: UnitPoint
        public var startLocation: CGPoint
    }

    /// The minimum delta required before the gesture succeeds.
    public var minimumAngleDelta: Angle

    public init(minimumAngleDelta: Angle = .degrees(1)) { self.minimumAngleDelta = minimumAngleDelta }

    nonisolated public static func _makeGesture(gesture: _GraphValue<Self>, inputs: _GestureInputs) -> _GestureOutputs<Value> {
        _GestureOutputs(phase: inputs.intern(.failed, id: .failedValue))
    }

    public typealias Body = Never
}

/// A gesture that recognizes a rotation motion, as `RotateGesture` was first written.
@available(OpenSwiftUI_v1_0, *)
public struct RotationGesture: PrimitiveGesture, Gesture {
    /// The minimum delta required before the gesture succeeds.
    public var minimumAngleDelta: Angle

    public init(minimumAngleDelta: Angle = .degrees(1)) { self.minimumAngleDelta = minimumAngleDelta }

    nonisolated public static func _makeGesture(gesture: _GraphValue<Self>, inputs: _GestureInputs) -> _GestureOutputs<Angle> {
        _GestureOutputs(phase: inputs.intern(.failed, id: .failedValue))
    }

    public typealias Value = Angle
    public typealias Body = Never
}
