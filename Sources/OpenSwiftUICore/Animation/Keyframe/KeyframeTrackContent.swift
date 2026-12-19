//
//  KeyframeTrackContent.swift
//  OpenSwiftUICore
//
//  Status: OpenSwiftUI's own, from the public interface and documentation, its curves measured
//  against iOS's KeyframeTimeline (motu's LabProbes.KeyframeCurvesProbe).

public import Foundation

// MARK: - KeyframeTrackContent

/// A group of keyframes that define an interpolation curve of an animatable value.
@available(OpenSwiftUI_v5_0, *)
public protocol KeyframeTrackContent<Value> {
    associatedtype Value: Animatable = Body.Value
    associatedtype Body: KeyframeTrackContent

    /// The composition of content that comprise the keyframe track.
    @KeyframeTrackContentBuilder<Value> var body: Body { get }

    /// The resolved keyframes of this content, appended to `resolved`.
    func _resolve(into resolved: inout _ResolvedKeyframeTrackContent<Value>)
}

@available(OpenSwiftUI_v5_0, *)
extension KeyframeTrackContent where Value == Body.Value {
    public func _resolve(into resolved: inout _ResolvedKeyframeTrackContent<Value>) {
        body._resolve(into: &resolved)
    }
}

@available(OpenSwiftUI_v5_0, *)
extension KeyframeTrackContent where Body == Self {
    public var body: Body {
        preconditionFailure("body should not be called on \(Self.self).")
    }
}

/// The keyframes of one track, in order.
@available(OpenSwiftUI_v5_0, *)
public struct _ResolvedKeyframeTrackContent<Value> where Value: Animatable {
    package enum Keyframe {
        case linear(to: Value.AnimatableData, duration: TimeInterval, curve: UnitCurve)
        case cubic(
            to: Value.AnimatableData, duration: TimeInterval,
            startVelocity: Value.AnimatableData?, endVelocity: Value.AnimatableData?
        )
        case spring(
            to: Value.AnimatableData, duration: TimeInterval?, spring: Spring, startVelocity: Value.AnimatableData?
        )
        case move(to: Value.AnimatableData)
    }

    package var keyframes: [Keyframe] = []
}

@available(*, unavailable)
extension _ResolvedKeyframeTrackContent: Sendable {}

// MARK: - Keyframes

/// A keyframe that uses simple linear interpolation.
@available(OpenSwiftUI_v5_0, *)
public struct LinearKeyframe<Value>: KeyframeTrackContent where Value: Animatable {
    var to: Value
    var duration: TimeInterval
    var timingCurve: UnitCurve

    /// Creates a new keyframe using the given value and timestamp.
    ///
    /// - Parameters:
    ///   - to: The value of the keyframe.
    ///   - duration: The duration of the segment defined by this keyframe.
    ///   - timingCurve: A unit curve that controls the speed of interpolation.
    public init(_ to: Value, duration: TimeInterval, timingCurve: UnitCurve = .linear) {
        self.to = to
        self.duration = duration
        self.timingCurve = timingCurve
    }

    public func _resolve(into resolved: inout _ResolvedKeyframeTrackContent<Value>) {
        resolved.keyframes.append(.linear(to: to.animatableData, duration: duration, curve: timingCurve))
    }

    public typealias Body = LinearKeyframe<Value>
}

@available(*, unavailable)
extension LinearKeyframe: Sendable {}

/// A keyframe that uses a cubic curve to smoothly interpolate between values.
///
/// If you don't specify a start or end velocity, the curve maintains smooth motion between
/// keyframes: adjacent cubic keyframes result in a Catmull-Rom spline, and beside another kind of
/// keyframe the velocity is that keyframe's where the two meet.
@available(OpenSwiftUI_v5_0, *)
public struct CubicKeyframe<Value>: KeyframeTrackContent where Value: Animatable {
    var to: Value
    var duration: TimeInterval
    var startVelocity: Value?
    var endVelocity: Value?

    /// Creates a new keyframe using the given value and timestamp.
    ///
    /// - Parameters:
    ///   - to: The value of the keyframe.
    ///   - duration: The duration of the segment defined by this keyframe.
    ///   - startVelocity: The velocity of the value at the beginning of the segment, or `nil` to
    ///     compute it from the keyframes around.
    ///   - endVelocity: The velocity of the value at the end of the segment, or `nil` to compute it
    ///     from the keyframes around.
    public init(_ to: Value, duration: TimeInterval, startVelocity: Value? = nil, endVelocity: Value? = nil) {
        self.to = to
        self.duration = duration
        self.startVelocity = startVelocity
        self.endVelocity = endVelocity
    }

    public func _resolve(into resolved: inout _ResolvedKeyframeTrackContent<Value>) {
        resolved.keyframes.append(.cubic(
            to: to.animatableData,
            duration: duration,
            startVelocity: startVelocity?.animatableData,
            endVelocity: endVelocity?.animatableData
        ))
    }

    public typealias Body = CubicKeyframe<Value>
}

@available(*, unavailable)
extension CubicKeyframe: Sendable {}

/// A keyframe that uses a spring function to interpolate to the given value.
@available(OpenSwiftUI_v5_0, *)
public struct SpringKeyframe<Value>: KeyframeTrackContent where Value: Animatable {
    var to: Value
    var duration: TimeInterval?
    var spring: Spring
    var startVelocity: Value?

    /// Creates a new keyframe using the given value and timestamp.
    ///
    /// - Parameters:
    ///   - to: The value of the keyframe.
    ///   - duration: The duration of the segment defined by this keyframe, or `nil` to use the
    ///     settling duration of the spring.
    ///   - spring: The spring that defines the shape of the segment.
    ///   - startVelocity: The velocity of the value at the start of the segment, or `nil` to
    ///     maintain smooth motion.
    public init(_ to: Value, duration: TimeInterval? = nil, spring: Spring = Spring(), startVelocity: Value? = nil) {
        self.to = to
        self.duration = duration
        self.spring = spring
        self.startVelocity = startVelocity
    }

    public func _resolve(into resolved: inout _ResolvedKeyframeTrackContent<Value>) {
        resolved.keyframes.append(.spring(
            to: to.animatableData,
            duration: duration,
            spring: spring,
            startVelocity: startVelocity?.animatableData
        ))
    }

    public typealias Body = SpringKeyframe<Value>
}

@available(*, unavailable)
extension SpringKeyframe: Sendable {}

/// A keyframe that immediately moves to the given value without interpolating.
@available(OpenSwiftUI_v5_0, *)
public struct MoveKeyframe<Value>: KeyframeTrackContent where Value: Animatable {
    var to: Value

    /// Creates a new keyframe using the given value.
    public init(_ to: Value) {
        self.to = to
    }

    public func _resolve(into resolved: inout _ResolvedKeyframeTrackContent<Value>) {
        resolved.keyframes.append(.move(to: to.animatableData))
    }

    public typealias Body = MoveKeyframe<Value>
}

@available(*, unavailable)
extension MoveKeyframe: Sendable {}

// MARK: - KeyframeTrackContentBuilder

/// The builder that creates keyframe track content from the keyframes that you define within a
/// closure.
@available(OpenSwiftUI_v5_0, *)
@resultBuilder
public struct KeyframeTrackContentBuilder<Value> where Value: Animatable {
    public static func buildExpression<K>(_ expression: K) -> K where Value == K.Value, K: KeyframeTrackContent {
        expression
    }

    @available(*, unavailable, message: "this expression does not conform to 'KeyframeTrackContent'")
    @_disfavoredOverload
    @_alwaysEmitIntoClient
    public static func buildExpression(_ invalid: Any) -> some KeyframeTrackContent<Value> {
        buildBlock()
    }

    public static func buildArray(_ components: [some KeyframeTrackContent<Value>]) -> some KeyframeTrackContent<Value> {
        KeyframeTrackContentSequence(components.map { component in { component._resolve(into: &$0) } })
    }

    public static func buildEither<First, Second>(first component: First) -> Conditional<Value, First, Second>
        where Value == First.Value, First: KeyframeTrackContent, Second: KeyframeTrackContent, First.Value == Second.Value {
        Conditional(storage: .first(component))
    }

    public static func buildEither<First, Second>(second component: Second) -> Conditional<Value, First, Second>
        where Value == First.Value, First: KeyframeTrackContent, Second: KeyframeTrackContent, First.Value == Second.Value {
        Conditional(storage: .second(component))
    }

    public static func buildPartialBlock<K>(first: K) -> K where Value == K.Value, K: KeyframeTrackContent {
        first
    }

    public static func buildPartialBlock(
        accumulated: some KeyframeTrackContent<Value>,
        next: some KeyframeTrackContent<Value>
    ) -> some KeyframeTrackContent<Value> {
        KeyframeTrackContentSequence([
            { accumulated._resolve(into: &$0) },
            { next._resolve(into: &$0) },
        ])
    }

    public static func buildBlock() -> some KeyframeTrackContent<Value> {
        KeyframeTrackContentSequence<Value>([])
    }
}

@available(*, unavailable)
extension KeyframeTrackContentBuilder: Sendable {}

@available(OpenSwiftUI_v5_0, *)
extension KeyframeTrackContentBuilder {
    /// A conditional result from the result builder.
    public struct Conditional<ConditionalValue, First, Second>: KeyframeTrackContent
        where ConditionalValue == First.Value, First: KeyframeTrackContent, Second: KeyframeTrackContent, First.Value == Second.Value {
        enum Storage {
            case first(First)
            case second(Second)
        }

        var storage: Storage

        public func _resolve(into resolved: inout _ResolvedKeyframeTrackContent<ConditionalValue>) {
            switch storage {
            case let .first(content): content._resolve(into: &resolved)
            case let .second(content): content._resolve(into: &resolved)
            }
        }

        public typealias Body = Conditional<ConditionalValue, First, Second>
        public typealias Value = ConditionalValue
    }
}

@available(*, unavailable)
extension KeyframeTrackContentBuilder.Conditional: Sendable {}

/// Content one after the other: what the builders make of several keyframes, of a loop, of none.
struct KeyframeTrackContentSequence<Value>: KeyframeTrackContent where Value: Animatable {
    typealias Resolve = (inout _ResolvedKeyframeTrackContent<Value>) -> Void

    var parts: [Resolve]

    init(_ parts: [Resolve]) {
        self.parts = parts
    }

    func _resolve(into resolved: inout _ResolvedKeyframeTrackContent<Value>) {
        for part in parts {
            part(&resolved)
        }
    }

    typealias Body = KeyframeTrackContentSequence<Value>
}
