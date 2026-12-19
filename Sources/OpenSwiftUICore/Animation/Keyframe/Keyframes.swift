//
//  Keyframes.swift
//  OpenSwiftUICore
//
//  Status: OpenSwiftUI's own, from the public interface and documentation.

public import Foundation

// MARK: - Keyframes

/// A type that defines changes to a value over time.
@available(OpenSwiftUI_v5_0, *)
public protocol Keyframes<Value> {
    /// The type of value animated by this keyframes type.
    associatedtype Value = Body.Value
    associatedtype Body: Keyframes

    /// The composition of content that comprise the keyframes.
    @KeyframesBuilder<Value> var body: Body { get }

    /// The tracks of these keyframes, appended to `resolved`.
    func _resolve(into resolved: inout _ResolvedKeyframes<Value>, initialValue: Value, initialVelocity: Value?)
}

@available(OpenSwiftUI_v5_0, *)
extension Keyframes where Value == Body.Value {
    public func _resolve(into resolved: inout _ResolvedKeyframes<Value>, initialValue: Value, initialVelocity: Value?) {
        body._resolve(into: &resolved, initialValue: initialValue, initialVelocity: initialVelocity)
    }
}

@available(OpenSwiftUI_v5_0, *)
extension Keyframes where Body == Never {
    public var body: Never {
        preconditionFailure("body should not be called on \(Self.self).")
    }
}

@available(OpenSwiftUI_v5_0, *)
extension Never: Keyframes {
    public func _resolve(into resolved: inout _ResolvedKeyframes<Never>, initialValue: Never, initialVelocity: Never?) {}
}

/// The tracks of a value's keyframes, each with what it sets of the value.
@available(OpenSwiftUI_v5_0, *)
public struct _ResolvedKeyframes<Value> {
    package struct Track {
        package var duration: TimeInterval
        /// Sets, on a value, what the track animates to what it is at a time.
        package var setValue: (inout Value, TimeInterval) -> Void
        /// Sets it to its velocity at a time.
        package var setVelocity: (inout Value, TimeInterval) -> Void
    }

    package var tracks: [Track] = []
}

@available(*, unavailable)
extension _ResolvedKeyframes: Sendable {}

// MARK: - KeyframeTrack

/// A sequence of keyframes animating a single property of a root type.
@available(OpenSwiftUI_v5_0, *)
public struct KeyframeTrack<Root, Value, Content>: Keyframes where Value == Content.Value, Content: KeyframeTrackContent {
    var keyPath: WritableKeyPath<Root, Value>
    var content: Content

    /// Creates an instance that animates the entire value from the root of the key path.
    ///
    /// - Parameter content: A keyframe collection builder closure containing the keyframes that
    ///   control the interpolation curve.
    public init(@KeyframeTrackContentBuilder<Root> content: () -> Content) where Root == Value {
        keyPath = \.self
        self.content = content()
    }

    /// Creates an instance that animates the property of the root value at the given key path.
    ///
    /// - Parameters:
    ///   - keyPath: The property to animate.
    ///   - content: A keyframe collection builder closure containing the keyframes that control the
    ///     interpolation curve.
    public init(_ keyPath: WritableKeyPath<Root, Value>, @KeyframeTrackContentBuilder<Value> content: () -> Content) {
        self.keyPath = keyPath
        self.content = content()
    }

    public func _resolve(into resolved: inout _ResolvedKeyframes<Root>, initialValue: Root, initialVelocity: Root?) {
        var track = _ResolvedKeyframeTrackContent<Value>()
        content._resolve(into: &track)
        let curve = KeyframeCurve(
            track.keyframes,
            initialValue: initialValue[keyPath: keyPath].animatableData,
            initialVelocity: initialVelocity?[keyPath: keyPath].animatableData
        )
        let keyPath = keyPath
        resolved.tracks.append(.init(
            duration: curve.duration,
            setValue: { $0[keyPath: keyPath].animatableData = curve.value(at: $1) },
            setVelocity: { $0[keyPath: keyPath].animatableData = curve.velocity(at: $1) }
        ))
    }

    public typealias Body = Never
}

@available(*, unavailable)
extension KeyframeTrack: Sendable {}

// MARK: - KeyframesBuilder

/// A builder that combines keyframe content values into a single value.
@available(OpenSwiftUI_v5_0, *)
@resultBuilder
public struct KeyframesBuilder<Value> {
    public static func buildExpression<K>(_ expression: K) -> K where Value == K.Value, K: KeyframeTrackContent {
        expression
    }

    @available(*, unavailable, message: "this expression does not conform to 'KeyframeTrackContent'")
    @_disfavoredOverload
    @_alwaysEmitIntoClient
    public static func buildExpression(_ invalid: Any) -> some KeyframeTrackContent<Value> where Value: Animatable {
        buildBlock()
    }

    public static func buildArray(_ components: [some KeyframeTrackContent<Value>]) -> some KeyframeTrackContent<Value> {
        KeyframeTrackContentBuilder<Value>.buildArray(components)
    }

    public static func buildEither<First, Second>(first component: First) -> KeyframeTrackContentBuilder<Value>.Conditional<Value, First, Second>
        where Value == First.Value, First: KeyframeTrackContent, Second: KeyframeTrackContent, First.Value == Second.Value {
        KeyframeTrackContentBuilder<Value>.buildEither(first: component)
    }

    public static func buildEither<First, Second>(second component: Second) -> KeyframeTrackContentBuilder<Value>.Conditional<Value, First, Second>
        where Value == First.Value, First: KeyframeTrackContent, Second: KeyframeTrackContent, First.Value == Second.Value {
        KeyframeTrackContentBuilder<Value>.buildEither(second: component)
    }

    public static func buildPartialBlock<K>(first: K) -> K where Value == K.Value, K: KeyframeTrackContent {
        first
    }

    public static func buildPartialBlock(
        accumulated: some KeyframeTrackContent<Value>,
        next: some KeyframeTrackContent<Value>
    ) -> some KeyframeTrackContent<Value> {
        KeyframeTrackContentBuilder<Value>.buildPartialBlock(accumulated: accumulated, next: next)
    }

    public static func buildBlock() -> some KeyframeTrackContent<Value> where Value: Animatable {
        KeyframeTrackContentBuilder<Value>.buildBlock()
    }

    public static func buildFinalResult<Content>(_ component: Content) -> KeyframeTrack<Value, Value, Content>
        where Value == Content.Value, Content: KeyframeTrackContent {
        KeyframeTrack { component }
    }

    public static func buildExpression<Content>(_ expression: Content) -> Content where Value == Content.Value, Content: Keyframes {
        expression
    }

    @available(*, unavailable, message: "this expression does not conform to 'Keyframes'")
    @_disfavoredOverload
    @_alwaysEmitIntoClient
    public static func buildExpression(_ invalid: Any) -> some Keyframes<Value> {
        buildBlock()
    }

    public static func buildPartialBlock<Content>(first: Content) -> Content where Value == Content.Value, Content: Keyframes {
        first
    }

    public static func buildPartialBlock(
        accumulated: some Keyframes<Value>,
        next: some Keyframes<Value>
    ) -> some Keyframes<Value> {
        KeyframesSequence([
            { accumulated._resolve(into: &$0, initialValue: $1, initialVelocity: $2) },
            { next._resolve(into: &$0, initialValue: $1, initialVelocity: $2) },
        ])
    }

    public static func buildBlock() -> some Keyframes<Value> {
        KeyframesSequence<Value>([])
    }

    public static func buildFinalResult<Content>(_ component: Content) -> Content where Value == Content.Value, Content: Keyframes {
        component
    }
}

@available(*, unavailable)
extension KeyframesBuilder: Sendable {}

/// Keyframes side by side: what the builder makes of several tracks, or of none.
private struct KeyframesSequence<Value>: Keyframes {
    typealias Resolve = (inout _ResolvedKeyframes<Value>, Value, Value?) -> Void

    var parts: [Resolve]

    init(_ parts: [Resolve]) {
        self.parts = parts
    }

    func _resolve(into resolved: inout _ResolvedKeyframes<Value>, initialValue: Value, initialVelocity: Value?) {
        for part in parts {
            part(&resolved, initialValue, initialVelocity)
        }
    }

    typealias Body = Never
}

// MARK: - KeyframeTimeline

/// A description of how a value changes over time, modeled using keyframes.
@available(OpenSwiftUI_v5_0, *)
public struct KeyframeTimeline<Value> {
    private var initialValue: Value
    private var resolved = _ResolvedKeyframes<Value>()

    /// Creates a new instance using the initial value and content that you provide.
    public init(initialValue: Value, @KeyframesBuilder<Value> content: () -> some Keyframes<Value>) {
        self.init(initialValue: initialValue, initialVelocity: nil, keyframes: content())
    }

    package init(initialValue: Value, initialVelocity: Value?, keyframes: some Keyframes<Value>) {
        self.initialValue = initialValue
        keyframes._resolve(into: &resolved, initialValue: initialValue, initialVelocity: initialVelocity)
    }

    /// The duration of the content in seconds: its longest track's.
    public var duration: TimeInterval {
        resolved.tracks.map(\.duration).max() ?? 0
    }

    /// Returns the interpolated value at the given time.
    public func value(time: Double) -> Value {
        var value = initialValue
        for track in resolved.tracks {
            track.setValue(&value, time)
        }
        return value
    }

    /// Returns the interpolated value at the given progress in the range zero to one.
    public func value(progress: Double) -> Value {
        value(time: progress * duration)
    }

    /// The velocity of what the tracks animate, at the given time; what none animates is as it was.
    package func velocity(time: Double) -> Value {
        var velocity = initialValue
        for track in resolved.tracks {
            track.setVelocity(&velocity, time)
        }
        return velocity
    }
}

@available(*, unavailable)
extension KeyframeTimeline: Sendable {}
