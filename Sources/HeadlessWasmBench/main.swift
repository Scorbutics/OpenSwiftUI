//
//  main.swift
//  HeadlessWasmBench
//
//  The engine's frame cost, the same code natively and in WebAssembly: a long list dragged by a finger,
//  a navigation push and pop, and springs, each stepped at 30 FPS on the renderer's clock
//  (`renderFrame(at:)`) as fast as it goes, every frame's phases timed by the frame tracer and its flat
//  binary display list encoded, as a browser's app worker would hand it on. The views are motu's frame
//  benchmark's (bench/frames), without the app stubs.
//
//  Usage: HeadlessWasmBench [passes] [cull]   (default 2 passes, culling on: `0` turns it off)
//  Writes a JSON line per frame to standard output and p50/p95/p99 per scenario to standard error.
//  Under a WASI runtime the font (OPENSWIFTUI_FONT) must be reachable: `wasmtime --dir /`.

import Foundation
@_spi(Headless) import OpenSwiftUI
@_spi(Headless) import OpenSwiftUICore

// MARK: - The views

struct BenchList: View {
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(0 ..< 150, id: \.self) { index in
                    HStack(spacing: 12) {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color(hue: Double(index % 12) / 12, saturation: 0.6, brightness: 0.9))
                            .frame(width: 44, height: 44)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Row \(index)").font(.headline)
                            Text("A line of detail under row \(index)").font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("\(index * 7 % 100)").font(.caption).padding(6).background(Capsule().fill(Color.gray.opacity(0.2)))
                    }
                    .padding(.horizontal)
                    .frame(height: 64)
                    Divider()
                }
            }
        }
    }
}

struct BenchNavigation: View {
    var pushed: Bool

    var body: some View {
        NavigationStack {
            List(0 ..< 20, id: \.self) { index in
                NavigationLink("Item \(index)") { Text("Item \(index)") }
            }
            .navigationTitle("Root")
            .navigationDestination(isPresented: .constant(pushed)) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Pushed").font(.title)
                    ForEach(0 ..< 8, id: \.self) { Text("Detail line \($0)") }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding()
                .navigationTitle("Level")
                .navigationBarTitleDisplayMode(.inline)
            }
        }
    }
}

struct BenchSprings: View {
    var moved: Bool
    static let curves: [Animation] = [.default, .spring(), .bouncy, .snappy, .smooth, .easeInOut,
                                      .interactiveSpring(), .spring(duration: 0.8, bounce: 0.3), .linear, .easeIn, .easeOut, .bouncy(extraBounce: 0.2)]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(0 ..< Self.curves.count, id: \.self) { index in
                Circle()
                    .fill(Color(hue: Double(index) / 12, saturation: 0.7, brightness: 0.9))
                    .frame(width: 40, height: 40)
                    .shadow(radius: 3)
                    .offset(x: moved ? 200 : 0)
                    .animation(Self.curves[index], value: moved)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding()
    }
}

// MARK: - The scenarios

struct Scenario {
    var name: String
    var seconds: Double
    var view: AnyView
    /// What happens at a frame, before it is rendered.
    var step: (_ frame: Int, _ time: Double, _ renderer: _HeadlessRenderer) -> Void
}

let width: CGFloat = 402, height: CGFloat = 874, scale: CGFloat = 3
let mid = width / 2

let scenarios: [Scenario] = [
    Scenario(name: "scroll", seconds: 6, view: AnyView(BenchList())) { frame, t, r in
        let flings: [(start: Int, from: CGFloat, to: CGFloat)] = [(5, 700, 250), (50, 700, 200), (95, 650, 250), (140, 250, 700)]
        for fling in flings {
            let k = frame - fling.start
            guard k >= 0, k <= 8 else { continue }
            let y = fling.from + (fling.to - fling.from) * CGFloat(k) / 8
            let phase: _HeadlessRenderer.TouchPhase = k == 0 ? .began : k == 8 ? .ended : .moved
            r.touch(phase, id: fling.start, at: CGPoint(x: mid, y: y), time: t)
        }
    },
    Scenario(name: "push-pop", seconds: 3, view: AnyView(BenchNavigation(pushed: false))) { frame, _, r in
        if frame == 9 { r.update(rootView: AnyView(BenchNavigation(pushed: true))) }
        if frame == 54 { r.update(rootView: AnyView(BenchNavigation(pushed: false))) }
    },
    Scenario(name: "springs", seconds: 4, view: AnyView(BenchSprings(moved: false))) { frame, _, r in
        if frame == 6 { r.update(rootView: AnyView(BenchSprings(moved: true))) }
        if frame == 66 { r.update(rootView: AnyView(BenchSprings(moved: false))) }
    },
]

// MARK: - The run

struct Line: Encodable {
    var platform: String
    var scenario: String
    var pass: Int
    var frame: Int
    var input: Double
    var update: Double
    var displayList: Double
    var encode: Double
    var engine: Double
    var items: Int
    var bytes: Int
}

func ms(_ seconds: Double) -> Double { (seconds * 1_000_000).rounded() / 1000 }

func percentile(_ values: [Double], _ p: Double) -> Double {
    guard !values.isEmpty else { return 0 }
    let sorted = values.sorted()
    return sorted[min(sorted.count - 1, Int((Double(sorted.count) * p).rounded(.up)) - 1)]
}

#if os(WASI)
let platform = "wasm32-wasi"
#else
let platform = "native"
#endif

let arguments = CommandLine.arguments
let passes = arguments.count > 1 ? Int(arguments[1]) ?? 2 : 2
let cull = arguments.count > 2 ? arguments[2] != "0" : true
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
let fps = 30.0

func say(_ text: String) { FileHandle.standardError.write(Data((text + "\n").utf8)) }
say("HeadlessWasmBench: \(platform), \(passes) passes, cull=\(cull), \(Int(width))x\(Int(height))@\(Int(scale))")

// MARK: - A sampler (native only, HEADLESS_BENCH_SAMPLE=<file>): a stack every 5 ms of CPU time while a
// scenario's first frame renders, written as raw return addresses with the process's mappings, for
// llvm-symbolizer. Diagnosis only: backtrace() in a signal handler is not async-signal-safe.
#if !os(WASI) && canImport(Glibc)
import Glibc

nonisolated(unsafe) var samples = UnsafeMutablePointer<UnsafeMutableRawPointer?>.allocate(capacity: 64 * 20000)
nonisolated(unsafe) var sampleDepths = UnsafeMutablePointer<Int32>.allocate(capacity: 20000)
nonisolated(unsafe) var sampleCount = 0
nonisolated(unsafe) var sampling = false
let sampleFile = ProcessInfo.processInfo.environment["HEADLESS_BENCH_SAMPLE"]

func startSampler() {
    guard sampleFile != nil else { return }
    var action = sigaction()
    action.__sigaction_handler.sa_handler = { _ in
        guard sampling, sampleCount < 20000 else { return }
        sampleDepths[sampleCount] = backtrace(samples + sampleCount * 64, 64)
        sampleCount += 1
    }
    action.sa_flags = SA_RESTART
    sigaction(SIGPROF, &action, nil)
    var timer = itimerval(it_interval: timeval(tv_sec: 0, tv_usec: 5000), it_value: timeval(tv_sec: 0, tv_usec: 5000))
    setitimer(__itimer_which_t(ITIMER_PROF.rawValue), &timer, nil)
}

func writeSamples() {
    guard let sampleFile else { return }
    var text = (try? String(contentsOfFile: "/proc/self/maps", encoding: .utf8)) ?? ""
    text += "SAMPLES\n"
    for i in 0 ..< sampleCount {
        text += (0 ..< Int(sampleDepths[i])).map { String(UInt(bitPattern: samples[i * 64 + $0]), radix: 16) }.joined(separator: " ") + "\n"
    }
    try? text.write(toFile: sampleFile, atomically: true, encoding: .utf8)
    say("HeadlessWasmBench: \(sampleCount) samples in \(sampleFile)")
}
#else
func startSampler() {}
func writeSamples() {}
nonisolated(unsafe) var sampling = false
#endif

startSampler()
for pass in 0 ..< passes {
    for scenario in scenarios {
        let made = Date()
        let renderer = _HeadlessRenderer(
            rootView: scenario.view, width: width, height: height, scale: scale,
            safeArea: EdgeInsets(top: 62, leading: 0, bottom: 34, trailing: 0), touches: true
        )
        renderer.tracesFrames = true
        renderer.cullsToBounds = cull
        sampling = pass == 0 && scenario.name == "scroll"
        _ = renderer.renderFrame(at: renderer.currentTime)
        sampling = false
        _ = renderer.takeFrameTimings()
        let firstFrame = Date().timeIntervalSince(made)
        let start = renderer.currentTime
        var lines: [Line] = []
        for frame in 0 ..< Int(scenario.seconds * fps) {
            let t = start + Double(frame + 1) / fps
            scenario.step(frame, t, renderer)
            let shot = renderer.renderFrame(at: t)
            let timings = renderer.takeFrameTimings()
            let encodeStart = Date()
            let bytes = shot.binaryEncoded()
            let encode = Date().timeIntervalSince(encodeStart)
            let input = timings.reduce(0.0) { $0 + $1.input }
            let update = timings.reduce(0.0) { $0 + $1.update }
            let displayList = timings.reduce(0.0) { $0 + $1.displayList }
            lines.append(Line(
                platform: platform, scenario: scenario.name, pass: pass, frame: frame, input: ms(input), update: ms(update),
                displayList: ms(displayList), encode: ms(encode), engine: ms(input + update + displayList + encode),
                items: shot.items.count, bytes: bytes.count
            ))
        }
        for line in lines {
            FileHandle.standardOutput.write(try! encoder.encode(line))
            FileHandle.standardOutput.write(Data("\n".utf8))
        }
        let engine = lines.map(\.engine)
        say("HeadlessWasmBench: pass \(pass) \(scenario.name): " + String(
            format: "first frame %.1f ms; engine+encode ms p50/p95/p99/max %.2f/%.2f/%.2f/%.2f; over 17 ms: %d of %d; items %d",
            firstFrame * 1000, percentile(engine, 0.5), percentile(engine, 0.95), percentile(engine, 0.99),
            engine.max() ?? 0, engine.filter { $0 > 17 }.count, engine.count, lines.last?.items ?? 0
        ))
    }
}
writeSamples()
