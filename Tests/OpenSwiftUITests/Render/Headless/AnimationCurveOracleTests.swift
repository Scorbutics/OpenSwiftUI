//
//  AnimationCurveOracleTests.swift
//  OpenSwiftUITests
//
//  The animations apps ask for most, against the oracle: motu's AnimationCurvesProbe (capture
//  50736231446) moved a marker 200 points with each, together, and sampled every frame where iOS drew
//  it. Its progress (0 at rest, 1 at its end, above 1 where a spring overshoots) at fixed times after
//  they began, read from those samples, is what each animation must reach here.

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) import OpenSwiftUI
import Testing

private struct Curves: View {
    static let curves: [(String, Animation)] = [
        ("default", .default),
        ("spring", .spring()),
        ("bouncy", .bouncy),
        ("snappy", .snappy),
        ("smooth", .smooth),
        ("easeInOut", .easeInOut),
        ("easeIn", .easeIn),
        ("easeOut", .easeOut),
        ("linear", .linear),
        ("interpolatingSpring170-15", .interpolatingSpring(stiffness: 170, damping: 15)),
        ("spring0.3-0.6", .spring(response: 0.3, dampingFraction: 0.6)),
        ("easeInOut0.6", .easeInOut(duration: 0.6)),
    ]

    @State var moved = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(0 ..< Self.curves.count, id: \.self) { index in
                Text(Self.curves[index].0)
                    .offset(x: moved ? 200 : 0)
                    .animation(Self.curves[index].1, value: moved)
            }
            Button("Move") { moved = true }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct AnimationCurveOracleTests {
    /// The times (seconds after the animations began) the oracle's progress is given at.
    static let times: [Double] = [0.05, 0.1, 0.15, 0.2, 0.25, 0.3, 0.4, 0.5, 0.6, 0.8, 1.0]

    /// Each animation's progress on the oracle at those times (capture 50736231446).
    static let oracle: [String: [CGFloat]] = [
        "default": [0.1278, 0.3559, 0.5721, 0.713, 0.8234, 0.8865, 0.9588, 0.9845, 0.9944, 0.9993, 0.9999],
        "spring": [0.1278, 0.3559, 0.5721, 0.713, 0.8234, 0.8865, 0.9588, 0.9845, 0.9944, 0.9993, 0.9999],
        "bouncy": [0.1407, 0.4198, 0.6978, 0.871, 0.9853, 1.0297, 1.0353, 1.0133, 1.0008, 0.999, 1.0],
        "snappy": [0.134, 0.3856, 0.629, 0.7838, 0.8963, 0.9525, 0.999, 1.0043, 1.0024, 1.0001, 1.0],
        "smooth": [0.1278, 0.3559, 0.5721, 0.713, 0.8234, 0.8865, 0.9588, 0.9845, 0.9944, 0.9993, 0.9999],
        "easeInOut": [0.041, 0.1698, 0.3786, 0.6217, 0.8304, 0.9591, 1.0, 1.0, 1.0, 1.0, 1.0],
        "easeIn": [0.0334, 0.1189, 0.2422, 0.3955, 0.5738, 0.7748, 1.0, 1.0, 1.0, 1.0, 1.0],
        "easeOut": [0.2254, 0.4264, 0.6048, 0.758, 0.8813, 0.9666, 1.0, 1.0, 1.0, 1.0, 1.0],
        "linear": [0.1429, 0.2858, 0.4286, 0.5715, 0.7144, 0.8572, 1.0, 1.0, 1.0, 1.0, 1.0],
        "interpolatingSpring170-15": [0.1626, 0.4812, 0.7814, 0.9863, 1.087, 1.1095, 1.053, 0.9998, 0.9881, 1.0002, 1.0],
        "spring0.3-0.6": [0.3371, 0.813, 1.0569, 1.0845, 1.0418, 1.0081, 0.9936, 0.9999, 1.0005, 1.0, 1.0],
        "easeInOut0.6": [0.0136, 0.0562, 0.1292, 0.2319, 0.3589, 0.5001, 0.7683, 0.9439, 1.0, 1.0, 1.0],
    ]

    @Test
    func eachAnimationMovesAsTheOraclesDoes() throws {
        let r = _HeadlessRenderer(rootView: AnyView(Curves()), width: 400, height: 600, scale: 1)
        r.enableAccessibility()
        _ = r.render()
        func xs() -> [String: CGFloat] {
            var out: [String: CGFloat] = [:]
            for item in r.renderFrame(after: 0).items where item.kind == .text {
                if let text = item.text { out[text] = item.frame[0] }
            }
            return out
        }
        let rest = xs()
        let id = try #require(r.accessibilityNodes().first { $0.label == "Move" && $0.actionable }?.id)
        #expect(r.performAccessibilityAction(on: id))
        // When they began: the linear one's progress, 0.35 s long, on the first frame it moved.
        while (xs()["linear"] ?? 0) == rest["linear"], r.currentTime < 1 { _ = r.renderFrame(after: 0.004) }
        let linear = (try #require(xs()["linear"]) - rest["linear"]!) / 200
        let began = r.currentTime - Double(linear) * 0.35
        var worst: [String: CGFloat] = [:]
        for (k, time) in Self.times.enumerated() {
            _ = r.renderFrame(after: began + time - r.currentTime)
            let now = xs()
            for (name, expected) in Self.oracle {
                let progress = (try #require(now[name]) - rest[name]!) / 200
                worst[name] = max(worst[name] ?? 0, abs(progress - expected[k]))
                #expect(abs(progress - expected[k]) < 0.02, "\(name) at \(time) s: \(progress), the oracle's \(expected[k])")
            }
        }
        print("CURVES worst difference:", worst.sorted { $0.key < $1.key }.map { "\($0.key) \(String(format: "%.4f", $0.value))" })
    }

    /// The spring presets as values on the oracle (Spring.value(target: 1, time:), every 50 ms from 0 to
    /// 1.5 s, capture 50736231446): no frame timing in them.
    static let springs: [(String, Spring, [Double])] = [
        ("Spring()", Spring(), [0.0000, 0.1313, 0.3577, 0.5620, 0.7154, 0.8210, 0.8900, 0.9336, 0.9605, 0.9767, 0.9864, 0.9921, 0.9955, 0.9974, 0.9985, 0.9992, 0.9995, 0.9997, 0.9998, 0.9999, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000]),
        ("smooth", .smooth, [0.0000, 0.1313, 0.3577, 0.5620, 0.7154, 0.8210, 0.8900, 0.9336, 0.9605, 0.9767, 0.9864, 0.9921, 0.9955, 0.9974, 0.9985, 0.9992, 0.9995, 0.9997, 0.9998, 0.9999, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000]),
        ("snappy", .snappy, [0.0000, 0.1382, 0.3881, 0.6177, 0.7864, 0.8945, 0.9564, 0.9880, 1.0016, 1.0059, 1.0060, 1.0046, 1.0031, 1.0018, 1.0010, 1.0004, 1.0002, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000]),
        ("bouncy", .bouncy, [0.0000, 0.1457, 0.4233, 0.6851, 0.8737, 0.9841, 1.0339, 1.0460, 1.0393, 1.0265, 1.0145, 1.0058, 1.0007, 0.9984, 0.9979, 0.9982, 0.9988, 0.9993, 0.9997, 1.0000, 1.0001, 1.0001, 1.0001, 1.0001, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000]),
        ("response0.55-damping0.825", Spring(response: 0.55, dampingRatio: 0.825), [0.0000, 0.1189, 0.3465, 0.5696, 0.7451, 0.8659, 0.9405, 0.9819, 1.0017, 1.0091, 1.0101, 1.0084, 1.0060, 1.0039, 1.0022, 1.0011, 1.0005, 1.0001, 1.0000, 0.9999, 0.9999, 0.9999, 0.9999, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000]),
        ("response0.3-damping0.6", Spring(response: 0.3, dampingRatio: 0.6), [0.0000, 0.3457, 0.8175, 1.0559, 1.0919, 1.0497, 1.0093, 0.9925, 0.9920, 0.9964, 0.9997, 1.0008, 1.0007, 1.0002, 1.0000, 0.9999, 0.9999, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000]),
        ("mass1-k170-c15", Spring(mass: 1, stiffness: 170, damping: 15), [0.0000, 0.1625, 0.4809, 0.7812, 0.9862, 1.0870, 1.1095, 1.0885, 1.0531, 1.0210, 0.9998, 0.9898, 0.9881, 0.9907, 0.9946, 0.9980, 1.0002, 1.0012, 1.0013, 1.0010, 1.0005, 1.0002, 1.0000, 0.9999, 0.9999, 0.9999, 0.9999, 1.0000, 1.0000, 1.0000, 1.0000]),
    ]

    @Test
    func eachSpringsValueIsTheOracles() {
        for (name, spring, values) in Self.springs {
            var worst = 0.0
            for (k, expected) in values.enumerated() {
                let value = spring.value(target: 1.0, time: Double(k) * 0.05)
                worst = max(worst, abs(value - expected))
                #expect(abs(value - expected) < 0.0006, "\(name) at \(Double(k) * 0.05) s: \(value), the oracle's \(expected)")
            }
            print("SPRING", name, String(format: "%.5f", worst))
        }
    }
}
#endif
