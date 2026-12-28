//
//  HeadlessBinaryDisplayListTests.swift
//  OpenSwiftUITests

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) import OpenSwiftUI
import Testing

private struct BinaryCard: View {
    var expanded: Bool
    var body: some View {
        VStack(spacing: 8) {
            Text("Hello, wörld")
                .font(.headline)
            Text("Second line, *italic*")
                .italic()
                .foregroundStyle(.blue)
            RoundedRectangle(cornerRadius: 12)
                .fill(LinearGradient(colors: [.red, .orange, .yellow], startPoint: .leading, endPoint: .trailing))
                .frame(width: expanded ? 180 : 90, height: 40)
                .shadow(color: .black.opacity(0.3), radius: 4, x: 0, y: 2)
            ZStack {
                Color.green
                Circle().fill(RadialGradient(colors: [.white, .blue], center: .center, startRadius: 2, endRadius: 30))
                    .frame(width: 30, height: 30)
            }
            .frame(width: 60, height: 60)
            .clipShape(Circle())
            Path { path in
                path.move(to: .zero)
                path.addQuadCurve(to: CGPoint(x: 40, y: 0), control: CGPoint(x: 20, y: 30))
                path.closeSubpath()
            }
            .fill(AngularGradient(colors: [.purple, .pink], center: .center), style: FillStyle(eoFill: true))
            .frame(width: 40, height: 30)
        }
        .animation(.spring(duration: 0.4, bounce: 0.2), value: expanded)
    }
}

// The headless host runs a whole view graph: OpenAttributeGraph cannot yet.
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag))
struct HeadlessBinaryDisplayListTests {
    /// Every field a snapshot has, each optional both set and not.
    private static let everyField = #"""
    {"width": 402, "height": 874.3333333333334, "scale": 3, "items": [
      {"kind": "fill", "frame": [0.5, 1.25, 100, 50.333333333333336], "identity": 7, "opacity": 0.5,
       "color": {"red": 1, "green": 0.5, "blue": 0.25, "alpha": 1}, "outline": "roundedRect", "cornerRadius": 12,
       "clips": [{"path": "M0 0L10 0L10 10Z", "evenOdd": true}, {"path": "M1 1L2 2Z", "evenOdd": false}, {"path": "M3 3Z"}],
       "shadow": {"color": {"red": 0, "green": 0, "blue": 0, "alpha": 0.3}, "radius": 4, "offset": [0, 2],
                  "clips": [{"path": "M0 0L5 0L5 5Z", "evenOdd": false}, {"path": "M2 2Z"}]}},
      {"kind": "fill", "frame": [0, 0, 40, 30], "identity": -3, "opacity": 1, "outline": "path",
       "path": "M0 0Q20 30 40 0Z", "evenOdd": false,
       "gradient": {"kind": "radial", "stops": [{"location": 0, "color": {"red": 1, "green": 1, "blue": 1, "alpha": 1}},
                                                 {"location": 0.75, "color": {"red": 0, "green": 0, "blue": 1, "alpha": 0.5}}],
                    "center": [20, 15], "startRadius": 2, "endRadius": 30, "aspect": 0.5}},
      {"kind": "fill", "frame": [1, 2, 3, 4], "identity": 9007199254740993, "opacity": 1, "outline": "path",
       "path": "M0 0L1 1Z", "evenOdd": true, "symbol": "star.fill",
       "gradient": {"kind": "linear", "stops": [], "start": [0, 0], "end": [40, 0]}},
      {"kind": "fill", "frame": [5, 6, 7, 8], "identity": 10, "opacity": 1,
       "shadow": {"color": {"red": 1, "green": 0, "blue": 0, "alpha": 1}, "radius": 0, "offset": [1, 1], "clips": []},
       "gradient": {"kind": "angular", "stops": [{"location": 1, "color": {"red": 0.1, "green": 0.2, "blue": 0.3, "alpha": 0.4}}],
                    "center": [3.5, 4], "startAngle": -1.5707963267948966, "endAngle": 4.71238898038469}},
      {"kind": "text", "frame": [16, 20, 120.5, 22], "identity": 11, "opacity": 1, "text": "Hello, wörld 👋",
       "glyphs": [{"x": 0, "baseline": 17.5, "text": "Hello,", "pointSize": 17, "weight": 0.3, "italic": false,
                   "font": "/app/Fonts/Brand-Semibold.ttf"},
                  {"x": 50.25, "baseline": 17.5, "text": "wörld 👋", "pointSize": 17, "weight": 0, "italic": true,
                   "color": {"red": 0, "green": 0.478, "blue": 1, "alpha": 1}}]},
      {"kind": "text", "frame": [0, 0, 0, 0], "identity": 12, "opacity": 1, "text": "", "glyphs": []},
      {"kind": "image", "frame": [0, 0, 24, 24], "identity": 13, "opacity": 0.25, "image": "/assets/icon.png",
       "color": {"red": 0, "green": 0, "blue": 0, "alpha": 1}},
      {"kind": "backdrop", "frame": [0, 0, 402, 90], "identity": 14, "opacity": 0.5,
       "backdrop": {"blur": 20, "saturation": 1.8, "curve": [0.1, 0.2, 0.8, 0.9]}},
      {"kind": "backdrop", "frame": [0, 0, 402, 90], "identity": 15, "opacity": 1, "backdrop": {"blur": 20, "saturation": 1}},
      {"kind": "image", "frame": [0, 0, 24, 24], "identity": 16, "opacity": 1, "image": "/assets/icon.png", "isUnsmoothed": true,
       "placement": {"matrix": [0, 1, -1, 0, 24, 0], "size": [24, 24]},
       "tone": [1, 0, 0, 0, 0.5, 0, 1, 0, 0, 0.5, 0, 0, 1, 0, 0.5, 0, 0, 0, 1, 0],
       "projection": {"matrix": [1, 0, 0.001, 0, 1, 0, 0, 0, 1], "around": 1},
       "blur": {"id": 3, "radius": 2.5, "around": 2}, "blends": [{"id": 1, "mode": 1, "around": 0}, {"id": 2, "mode": 22, "around": 1}]},
      {"kind": "text", "frame": [0, 0, 50, 22], "identity": 17, "opacity": 1, "text": "a b",
       "glyphs": [{"x": 0, "baseline": 17, "text": "a", "pointSize": 17, "weight": 0, "italic": false},
                  {"x": 20, "baseline": 17, "text": "b", "pointSize": 17, "weight": 0, "italic": false, "width": 9.5,
                   "strikethrough": {"red": 1, "green": 0, "blue": 0, "alpha": 1}}]},
      {"kind": "other", "frame": [], "identity": 0, "opacity": 0}
    ]}
    """#

    @Test
    func everyFieldRoundTrips() throws {
        let snapshot = try JSONDecoder().decode(_HeadlessSnapshot.self, from: Data(Self.everyField.utf8))
        let bytes = snapshot.binaryEncoded()
        #expect(try _HeadlessSnapshot(binary: bytes) == snapshot)
        // Strings are kept once: the same text item twice adds its record, its two glyph runs and
        // its frame's four numbers, and no string.
        var twice = snapshot
        twice.items.append(snapshot.items[4])
        #expect(twice.binaryEncoded().count == bytes.count + 96 + 2 * 64 + 4 * 8)
    }

    @Test
    func framesOfAnAnimationRoundTrip() throws {
        let renderer = _HeadlessRenderer(rootView: AnyView(BinaryCard(expanded: false)), width: 240, scale: 3)
        var frames = [renderer.renderFrame(at: 0)]
        renderer.update(rootView: AnyView(BinaryCard(expanded: true)))
        for frame in 1...12 {
            frames.append(renderer.renderFrame(at: Double(frame) / 30))
        }
        frames.append(renderer.render())
        // What the frames carry: text runs, gradients of each kind, a shadow, clips, a path.
        let items = frames.flatMap(\.items)
        #expect(items.contains { $0.glyphs?.isEmpty == false })
        #expect(Set(items.compactMap(\.gradient?.kind)) == [.linear, .radial, .angular])
        #expect(items.contains { $0.shadow != nil })
        #expect(items.contains { $0.clips?.isEmpty == false })
        #expect(items.contains { $0.path != nil })
        for snapshot in frames {
            #expect(try _HeadlessSnapshot(binary: snapshot.binaryEncoded()) == snapshot)
        }
        // The frames differ: the binary form carries the motion.
        #expect(Set(frames.map { $0.binaryEncoded() }).count > 5)
    }

    @Test
    func theHeaderAndTheFirstItemAreWhereTheSpecSays() throws {
        let snapshot = try JSONDecoder().decode(_HeadlessSnapshot.self, from: Data(Self.everyField.utf8))
        let bytes = snapshot.binaryEncoded()
        func u32(_ offset: Int) -> Int {
            Int(bytes[offset]) | Int(bytes[offset + 1]) << 8 | Int(bytes[offset + 2]) << 16 | Int(bytes[offset + 3]) << 24
        }
        func f64(_ offset: Int) -> Double {
            Double(bitPattern: (0..<8).reduce(UInt64(0)) { $0 | UInt64(bytes[offset + $1]) << (8 * $1) })
        }
        #expect(Array(bytes[0..<4]) == Array("OSDL".utf8))
        #expect(bytes[4] == 4 && bytes[5] == 0)
        #expect(f64(8) == 402 && f64(16) == 874.3333333333334 && f64(24) == 3)
        #expect(u32(32) == snapshot.items.count)
        #expect(u32(68) == bytes.count)
        let numbers = u32(56)
        let items = 72 + numbers * 8
        #expect(items % 8 == 0)
        // The first item's frame: its first number's index and count, then the numbers themselves.
        let first = u32(items + 40)
        #expect(u32(items + 44) == 4)
        #expect((0..<4).map { f64(72 + (first + $0) * 8) } == [0.5, 1.25, 100, 50.333333333333336])
    }

    @Test
    func aBufferThatIsNotOneIsRefused() throws {
        let snapshot = try JSONDecoder().decode(_HeadlessSnapshot.self, from: Data(Self.everyField.utf8))
        let bytes = snapshot.binaryEncoded()
        #expect(throws: _HeadlessBinaryDisplayListError.notADisplayList) { try _HeadlessSnapshot(binary: [UInt8](repeating: 0, count: 80)) }
        #expect(throws: _HeadlessBinaryDisplayListError.truncated) { try _HeadlessSnapshot(binary: bytes.dropLast()) }
        var newer = bytes
        newer[4] = 3
        #expect(throws: _HeadlessBinaryDisplayListError.unsupportedVersion(3)) { try _HeadlessSnapshot(binary: newer) }
        var older = bytes
        older[4] = 1
        #expect(throws: _HeadlessBinaryDisplayListError.unsupportedVersion(1)) { try _HeadlessSnapshot(binary: older) }
    }
}
#endif
