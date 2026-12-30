//
//  HeadlessTimerTests.swift
//  OpenSwiftUITests

#if !canImport(Darwin)
import Foundation
@_spi(Headless) @testable import OpenSwiftUI
import Testing

@MainActor
struct HeadlessTimerTests {
    private struct Counting: View {
        let start = Date()

        var body: some View {
            HStack {
                Text(start, style: .timer)
                Text(timerInterval: start ... start.addingTimeInterval(600), countsDown: true)
                Text(start.addingTimeInterval(-7500), style: .relative)
                Text(verbatim: "beside")
            }
        }
    }

    /// Three unseen timer apps (pomodoro-timer-ios, FastingTracker, FastingTimer) stopped as their timer appeared.
    @Test
    func timersAreDrawnAndTick() {
        let renderer = _HeadlessRenderer(rootView: AnyView(Counting().environment(\.locale, Locale(identifier: "en_US"))), width: 402, height: 874, scale: 1, touches: true)
        func texts() -> [String] {
            for _ in 0 ..< 3 { RunLoop.flushObservers() }
            return renderer.renderFrame(after: 1.0 / 60).items.compactMap(\.text)
        }
        let first = texts()
        #expect(first.contains("0:00"))
        #expect(first.contains("10:00") || first.contains("9:59"))
        #expect(first.contains("2 hr, 5 min"))
        #expect(first.contains("beside"))
        // The date is the clock's: both it and the frames' time go by.
        for _ in 0 ..< 13 {
            Thread.sleep(forTimeInterval: 0.2)
            for _ in 0 ..< 12 { _ = texts() }
        }
        let later = texts()
        #expect(later.contains("0:03") || later.contains("0:02"))
        #expect(later.contains("9:58") || later.contains("9:57"))
    }
}
#endif
