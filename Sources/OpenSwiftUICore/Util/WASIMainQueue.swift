//
//  WASIMainQueue.swift
//  OpenSwiftUICore
//
//  Status: OpenSwiftUI addition. WASI has no Dispatch and no run loop: what other platforms hand to
//  the main queue or a main run loop timer waits here, and runs when a host drains it, after each
//  frame it renders (`ViewRendererHost.render`).

#if os(WASI)

/// The work other platforms send to the main queue or schedule on the main run loop.
package enum WASIMainQueue {
    private struct Work {
        var deadline: Double
        var body: () -> Void
    }

    nonisolated(unsafe) private static var pending: [Work] = []

    /// Runs `body` at the next drain.
    package static func async(_ body: @escaping () -> Void) {
        pending.append(Work(deadline: -.infinity, body: body))
    }

    /// Runs `body` at the first drain `delay` seconds (wall clock) or more from now.
    package static func asyncAfter(_ delay: Double, _ body: @escaping () -> Void) {
        pending.append(Work(deadline: Time.systemUptime.seconds + delay, body: body))
    }

    /// Work that runs at the first drain `delay` seconds or more from now, unless it is invalidated
    /// first: a run loop timer's part (Foundation's `Timer` needs CoreFoundation's run loop).
    package final class Timer {
        package private(set) var isValid = true

        package func invalidate() {
            isValid = false
        }
    }

    @discardableResult
    package static func schedule(after delay: Double, _ body: @escaping () -> Void) -> Timer {
        let timer = Timer()
        asyncAfter(delay) {
            guard timer.isValid else { return }
            timer.invalidate()
            body()
        }
        return timer
    }

    /// Seconds until the earliest work is due (0 when some is due now); nil when there is none.
    package static var nextDue: Double? {
        guard let deadline = pending.map(\.deadline).min() else { return nil }
        return max(deadline - Time.systemUptime.seconds, 0)
    }

    /// Runs what is due, in the order it was added; work it adds waits for the next drain.
    package static func drain() {
        guard !pending.isEmpty else { return }
        let now = Time.systemUptime.seconds
        let work = pending
        pending = []
        for item in work {
            if item.deadline <= now {
                item.body()
            } else {
                pending.append(item)
            }
        }
    }
}

#endif
