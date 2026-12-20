//
//  KeyframeCurve.swift
//  OpenSwiftUICore
//
//  Status: OpenSwiftUI's own, its curves measured against iOS's KeyframeTimeline (motu's
//  LabProbes.KeyframeCurvesProbe).

package import Foundation

/// The curve one track's keyframes make from where the value starts: a segment a keyframe, each from
/// where the last one left the value.
///
/// As iOS 18.5's `KeyframeTimeline` answers (motu's LabProbes.KeyframeCurvesProbe): a spring ends where
/// its duration leaves it, not at its target; nothing guards a linear or cubic keyframe that lasts no
/// time, whose velocity is infinite.
package struct KeyframeCurve<Data> where Data: VectorArithmetic {
    package struct Segment {
        package enum Shape {
            case linear(UnitCurve)
            case cubic(startVelocity: Data, endVelocity: Data)
            case spring(Spring, startVelocity: Data)
            case move
        }

        package var start: TimeInterval
        package var duration: TimeInterval
        package var from: Data
        package var to: Data
        package var shape: Shape

        /// The value `time` into the segment.
        func value(_ time: TimeInterval) -> Data {
            let delta = to - from
            switch shape {
            case let .linear(curve):
                return from + delta.scaled(by: curve.value(at: time / duration))
            case let .cubic(startVelocity, endVelocity):
                // A cubic Hermite curve.
                let t = time / duration
                let (t2, t3) = (t * t, t * t * t)
                return from + delta.scaled(by: 3 * t2 - 2 * t3)
                    + startVelocity.scaled(by: (t3 - 2 * t2 + t) * duration)
                    + endVelocity.scaled(by: (t3 - t2) * duration)
            case let .spring(spring, startVelocity):
                return from + spring.value(target: delta, initialVelocity: startVelocity, time: time)
            case .move:
                return to
            }
        }

        /// The velocity `time` into the segment, per second.
        func velocity(_ time: TimeInterval) -> Data {
            let delta = to - from
            switch shape {
            case let .linear(curve):
                return delta.scaled(by: curve.velocity(at: time / duration) / duration)
            case let .cubic(startVelocity, endVelocity):
                let t = time / duration
                let t2 = t * t
                return delta.scaled(by: (6 * t - 6 * t2) / duration)
                    + startVelocity.scaled(by: 3 * t2 - 4 * t + 1)
                    + endVelocity.scaled(by: 3 * t2 - 2 * t)
            case let .spring(spring, startVelocity):
                return spring.velocity(target: delta, initialVelocity: startVelocity, time: time)
            case .move:
                return .zero
            }
        }
    }

    package var initialValue: Data
    package var segments: [Segment] = []
    package var duration: TimeInterval { segments.last.map { $0.start + $0.duration } ?? 0 }

    package init<Value>(
        _ keyframes: [_ResolvedKeyframeTrackContent<Value>.Keyframe],
        initialValue: Data,
        initialVelocity: Data?
    ) where Value: Animatable, Value.AnimatableData == Data {
        self.initialValue = initialValue
        var value = initialValue
        var time: TimeInterval = 0
        // The velocity the last keyframe leaves the value with.
        var velocity = initialVelocity ?? .zero
        // The value the last keyframe names, which a spring cut short does not reach.
        var target = initialValue
        // Where two cubics join and the later names no start velocity, the spline's velocity there:
        // the later starts with it even where the earlier names another to end with. It is the
        // spline's through the values the keyframes name: after a spring cut short, the earlier ends
        // with the velocity from where the spring got to, and the later starts with the one from its
        // target (iOS: -3.33 a second between 10 and 8, the spring at 7.154).
        var splineVelocity: Data?
        for (index, keyframe) in keyframes.enumerated() {
            let segment: Segment
            var nextSplineVelocity: Data?
            switch keyframe {
            case let .move(to):
                segment = Segment(start: time, duration: 0, from: value, to: to, shape: .move)
            case let .linear(to, duration, curve):
                segment = Segment(start: time, duration: duration, from: value, to: to, shape: .linear(curve))
            case let .spring(to, duration, spring, startVelocity):
                let start = startVelocity ?? velocity
                segment = Segment(
                    start: time,
                    duration: duration ?? Self.settlingDuration(spring, target: to - value, initialVelocity: start),
                    from: value,
                    to: to,
                    shape: .spring(spring, startVelocity: start)
                )
            case let .cubic(to, duration, startVelocity, endVelocity):
                /// The velocity of a Catmull-Rom spline at the join: from the value before it to the
                /// value after it.
                func spline(from start: Data, to end: Data, _ length: TimeInterval) -> Data {
                    (end - start).scaled(by: 1 / (duration + length))
                }
                let end: Data
                switch index + 1 < keyframes.count ? keyframes[index + 1] : nil {
                case nil, .move:
                    end = .zero
                case let .linear(next, length, curve):
                    end = (next - to).scaled(by: curve.velocity(at: 0) / length)
                case let .spring(next, length, _, startVelocity):
                    // A spring that names no duration counts as long as this keyframe.
                    end = startVelocity ?? spline(from: value, to: next, length ?? duration)
                case let .cubic(next, length, startVelocity, _):
                    nextSplineVelocity = spline(from: target, to: next, length)
                    end = startVelocity ?? spline(from: value, to: next, length)
                }
                segment = Segment(
                    start: time,
                    duration: duration,
                    from: value,
                    to: to,
                    shape: .cubic(
                        startVelocity: startVelocity ?? splineVelocity ?? velocity,
                        endVelocity: endVelocity ?? end
                    )
                )
            }
            segments.append(segment)
            splineVelocity = nextSplineVelocity
            velocity = segment.velocity(segment.duration)
            // Where a spring got to; every other keyframe ends at its value.
            if case .spring = segment.shape { value = segment.value(segment.duration) } else { value = segment.to }
            target = segment.to
            time += segment.duration
        }
    }

    /// How long a spring keyframe that names no duration lasts: until the spring stays within a
    /// ten-thousandth of its target (iOS: 1.2 s for 10 from rest, 1.1 s for -2.8 at 25.6 a second,
    /// which only a limit of 0.00008 to 0.00014 gives).
    private static func settlingDuration(_ spring: Spring, target: Data, initialVelocity: Data) -> TimeInterval {
        spring.settlingDuration(target: target, initialVelocity: initialVelocity, epsilon: 0.0001)
    }

    /// The segment a time falls in: where two meet it is still the first, so a move shows only past its
    /// moment. Past the last one, its end.
    private func place(_ time: TimeInterval) -> (segment: Segment, time: TimeInterval)? {
        if let segment = segments.first(where: { time <= $0.start + $0.duration }) {
            return (segment, time - segment.start)
        }
        return segments.last.map { ($0, $0.duration) }
    }

    package func value(at time: TimeInterval) -> Data {
        guard time >= 0, let (segment, time) = place(time) else { return initialValue }
        return segment.value(time)
    }

    package func velocity(at time: TimeInterval) -> Data {
        guard time >= 0, time < duration, let (segment, time) = place(time) else { return .zero }
        return segment.velocity(time)
    }
}
