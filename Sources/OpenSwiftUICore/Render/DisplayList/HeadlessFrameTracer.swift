//
//  HeadlessFrameTracer.swift
//  OpenSwiftUICore
//
//  Status: OpenSwiftUI addition. Times the phases of each frame a headless renderer
//  (`_HeadlessRenderer`) draws, as data, for a host that measures how long a frame takes.

public import Foundation

// MARK: - _HeadlessFrameTiming

/// How long one frame of a ``_HeadlessRenderer`` took, phase by phase, in seconds of wall-clock time.
///
/// A frame is one pass of the renderer over the view graph. A settled render
/// (``_HeadlessRenderer/render()``) is several frames: the first, then one per step of the
/// animations it runs to their end.
@_spi(Headless)
public struct _HeadlessFrameTiming: Codable, Equatable, Sendable {
    /// The frame's time on the renderer's clock, in seconds.
    public var timestamp: Double

    /// Input, timers and state changes: the touches sent since the last frame, the clock moving on,
    /// the transactions the graph had queued (state changes) and the host's own changes (its root
    /// view, size, environment).
    public var input: Double

    /// The graph brought up to date at the frame's time: bodies, layout and every output the host
    /// asked for.
    public var update: Double

    /// The display list read from the graph and handed off: for the frame a render returns, the
    /// ``_HeadlessSnapshot`` built from it.
    public var displayList: Double

    /// The three phases together.
    public var total: Double {
        input + update + displayList
    }

    public init(timestamp: Double, input: Double, update: Double, displayList: Double) {
        self.timestamp = timestamp
        self.input = input
        self.update = update
        self.displayList = displayList
    }
}

// MARK: - HeadlessFrameTracer

/// Records ``_HeadlessFrameTiming`` for a headless host. Off unless
/// `OPENSWIFTUI_HEADLESS_FRAME_TRACE` is set, or the renderer is asked to trace.
///
/// ``ViewRendererHost/render(interval:updateDisplayList:targetTimestamp:)`` marks the end of each
/// phase on ``active``: nil unless a tracing headless host is rendering, so a host that does not
/// trace pays one load and one branch per mark.
final package class HeadlessFrameTracer {
    /// The variable that turns tracing on for every headless renderer of the process.
    package static let environmentKey = "OPENSWIFTUI_HEADLESS_FRAME_TRACE"

    package static let isEnabledByEnvironment: Bool =
        ProcessEnvironment.bool(forKey: environmentKey) ?? false

    /// The tracer of the host rendering now, if it traces. Set and read under the update lock.
    nonisolated(unsafe) package static var active: HeadlessFrameTracer?

    package private(set) var timings: [_HeadlessFrameTiming] = []

    /// Input received between frames (touches), counted in the next frame.
    private var pendingInput: Double = 0
    private var phaseStart: Double = 0
    private var frame: _HeadlessFrameTiming?

    package init() {}

    private static var now: Double {
        Time.systemUptime.seconds
    }

    /// Runs `body` with this tracer active (or `tracer` nil: none), restoring the one before.
    package static func with<R>(_ tracer: HeadlessFrameTracer?, _ body: () -> R) -> R {
        guard let tracer else { return body() }
        let previous = active
        active = tracer
        defer { active = previous }
        return body()
    }

    /// Times input that reaches the graph between frames (a touch); it counts in the next frame.
    package func input<R>(_ body: () -> R) -> R {
        let start = Self.now
        defer { pendingInput += Self.now - start }
        return body()
    }

    /// A frame starts: the renderer's clock reads `timestamp`.
    package func beginFrame(at timestamp: Time) {
        finishFrame()
        frame = _HeadlessFrameTiming(timestamp: timestamp.seconds, input: pendingInput, update: 0, displayList: 0)
        pendingInput = 0
        phaseStart = Self.now
    }

    /// Input, timers and state changes are applied.
    package func endInput() {
        let now = Self.now
        frame?.input += now - phaseStart
        phaseStart = now
    }

    /// The graph is up to date.
    package func endUpdate() {
        let now = Self.now
        frame?.update += now - phaseStart
        phaseStart = now
    }

    /// The display list is handed to the renderer (none for a headless host).
    package func endFrame() {
        let now = Self.now
        frame?.displayList += now - phaseStart
        phaseStart = now
    }

    /// Times the hand-off of the last frame's display list (a snapshot built from it).
    package func handOff<R>(_ body: () -> R) -> R {
        let start = Self.now
        defer {
            if frame != nil {
                frame?.displayList += Self.now - start
            } else if var last = timings.popLast() {
                last.displayList += Self.now - start
                timings.append(last)
            }
            finishFrame()
        }
        return body()
    }

    /// Ends the open frame, if any.
    package func finishFrame() {
        if let frame {
            timings.append(frame)
            self.frame = nil
        }
    }

    /// The frames recorded, the open one ended; the record starts afresh.
    package func takeTimings() -> [_HeadlessFrameTiming] {
        finishFrame()
        defer { timings.removeAll() }
        return timings
    }
}
