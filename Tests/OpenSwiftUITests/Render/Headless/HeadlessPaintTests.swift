//
//  HeadlessPaintTests.swift
//  OpenSwiftUITests

#if !canImport(CoreGraphics)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
import OpenSwiftUI
import Testing

// MARK: - The stroker

@MainActor
struct PathStrokerTests {
    private func line(_ points: [CGPoint], closed: Bool = false) -> Path {
        var path = Path()
        path.addLines(points)
        if closed { path.closeSubpath() }
        return path
    }

    private func points(_ path: Path) -> [CGPoint] {
        var points: [CGPoint] = []
        path.forEach { element in
            switch element {
            case let .move(to: p), let .line(to: p): points.append(p)
            default: break
            }
        }
        return points
    }

    private func bounds(_ path: Path) -> CGRect {
        let ps = points(path)
        let xs = ps.map(\.x), ys = ps.map(\.y)
        return CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
    }

    private func subpaths(_ path: Path) -> Int {
        var count = 0
        path.forEach { if case .move = $0 { count += 1 } }
        return count
    }

    /// TimingCurves' grid line, as SwiftUI prints its outline (SWIFTUI_PRINT_TREE, oracle run
    /// 49976586837): `-0.35 0 m -0.35 10.6667 l 0.35 10.6667 l 0.35 0 l -0.35 0 l h`.
    @Test
    func aSegmentIsOutlinedAsCoreGraphicsOutlinesIt() {
        let stroked = line([CGPoint(x: 0, y: 0), CGPoint(x: 0, y: 10)]).strokedPath(StrokeStyle(lineWidth: 0.7))
        #expect(points(stroked) == [
            CGPoint(x: -0.35, y: 0), CGPoint(x: -0.35, y: 10), CGPoint(x: 0.35, y: 10),
            CGPoint(x: 0.35, y: 0), CGPoint(x: -0.35, y: 0),
        ])
    }

    @Test
    func aLineIsAsWideAsTheStroke() {
        let stroked = line([CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 0)]).strokedPath(StrokeStyle(lineWidth: 2))
        #expect(bounds(stroked) == CGRect(x: 0, y: -1, width: 10, height: 2))
    }

    @Test
    func squareAndRoundCapsReachPastTheEnds() {
        let segment = line([CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 0)])
        let square = segment.strokedPath(StrokeStyle(lineWidth: 2, lineCap: .square))
        #expect(bounds(square) == CGRect(x: -1, y: -1, width: 12, height: 2))
        let round = bounds(segment.strokedPath(StrokeStyle(lineWidth: 2, lineCap: .round)))
        #expect(abs(round.minX + 1) < 1e-9 && abs(round.maxX - 11) < 1e-9)
    }

    @Test
    func aMiterReachesTheCornerAndABevelCutsIt() {
        let corner = line([CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 0), CGPoint(x: 10, y: 10)])
        let miter = points(corner.strokedPath(StrokeStyle(lineWidth: 2, lineJoin: .miter)))
        #expect(miter.contains(CGPoint(x: 11, y: -1)))
        let bevel = points(corner.strokedPath(StrokeStyle(lineWidth: 2, lineJoin: .bevel)))
        #expect(!bevel.contains(CGPoint(x: 11, y: -1)))
        // Past the limit a miter is a bevel: a right angle's miter is √2 times the width.
        let limited = points(corner.strokedPath(StrokeStyle(lineWidth: 2, lineJoin: .miter, miterLimit: 1.4)))
        #expect(!limited.contains(CGPoint(x: 11, y: -1)))
    }

    @Test
    func aSlightTurnOfARoundLineIsNoCircle() {
        let round = StrokeStyle(lineWidth: 2, lineJoin: .round)
        let slight = line([CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 0), CGPoint(x: 20, y: 1)]).strokedPath(round)
        let sharp = line([CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 0), CGPoint(x: 10, y: 10)]).strokedPath(round)
        #expect(points(slight).count <= 14)
        #expect(points(sharp).count > 14)
    }

    @Test
    func aClosedPathIsJoinedAllAround() {
        let square = line([CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 0), CGPoint(x: 10, y: 10), CGPoint(x: 0, y: 10)], closed: true)
        let stroked = square.strokedPath(StrokeStyle(lineWidth: 2))
        #expect(bounds(stroked) == CGRect(x: -1, y: -1, width: 12, height: 12))
        // Four sides, four corners.
        #expect(subpaths(stroked) == 8)
    }

    @Test
    func dashesCutTheLine() {
        let segment = line([CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 0)])
        let dashed = segment.strokedPath(StrokeStyle(lineWidth: 2, dash: [2, 2]))
        #expect(subpaths(dashed) == 3)
        let shifted = segment.strokedPath(StrokeStyle(lineWidth: 2, dash: [2, 2], dashPhase: 1))
        // 0–1, 3–5, 7–9
        #expect(subpaths(shifted) == 3)
        #expect(bounds(shifted) == CGRect(x: 0, y: -1, width: 9, height: 2))
    }

    @Test
    func curvesAreFollowed() {
        var arc = Path()
        arc.move(to: CGPoint(x: 0, y: 0))
        arc.addQuadCurve(to: CGPoint(x: 20, y: 0), control: CGPoint(x: 10, y: 20))
        let box = bounds(arc.strokedPath(StrokeStyle(lineWidth: 2)))
        // The curve peaks at y = 10.
        #expect(abs(box.maxY - 11) < 0.1)
    }
}

// MARK: - The snapshot

@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag))
struct HeadlessPaintTests {
    /// An app that draws a picture in a view's body has it rendered there and then, in a list's rows too.
    @Test
    func aViewIsRenderedWhileAnotherUpdates() throws {
        struct Row: View {
            let width: CGFloat
            init(_ index: Int) {
                let picture = Text("row \(index)").frame(width: 40 + CGFloat(index), height: 20).background(Color.red)
                width = _HeadlessRenderer(rootView: AnyView(picture), width: 100, height: 100).render().items.first { $0.kind == .fill }?.frame[2] ?? 0
            }
            var body: some View { Color.blue.frame(width: width, height: 10) }
        }
        struct Page: View {
            @State private var count = 1
            var body: some View { VStack { ForEach(0 ..< count, id: \.self) { Row($0) } }.onAppear { count = 3 } }
        }
        let items = _HeadlessRenderer(rootView: AnyView(Page()), width: 200, height: 200).render().items
        #expect(items.map { $0.frame[2] } == [40, 41, 42])
    }

    /// motu's recording of LightBulb, run 51821589681: a light blended by colour is not seen on black.
    @Test
    func aBlendModeIsItsItems() throws {
        let content = ZStack {
            Color.red
            ZStack { Color.green; Color.blue }.blendMode(.color)
        }
        let items = _HeadlessRenderer(rootView: AnyView(content), width: 10, height: 10).render().items
        #expect(items.map { $0.blends?.map(\.mode) } == [nil, [14], [14]])
        #expect(items[1].blends == items[2].blends)
        // In a group, with the group's: a group that blends nothing is none.
        let grouped = _HeadlessRenderer(rootView: AnyView(content.compositingGroup()), width: 10, height: 10).render().items
        #expect(grouped.map { $0.blends?.map(\.mode) } == [[0], [0, 14], [0, 14]])
        let plain = _HeadlessRenderer(rootView: AnyView(Color.red.compositingGroup()), width: 10, height: 10).render().items
        #expect(plain.map(\.blends) == [nil])
    }

    /// motu's recording of Cards, run 51817837496: a material shows the page under it, not its own shadow.
    @Test
    func aMaterialsShadowIsOnlyAroundIt() throws {
        let card = Color.clear.background(.ultraThinMaterial).clipShape(RoundedRectangle(cornerRadius: 10)).shadow(radius: 5).padding(20)
        let shadows = _HeadlessRenderer(rootView: AnyView(card), width: 100, height: 100).render().items.filter { $0.shadow != nil }
        #expect(!shadows.isEmpty)
        #expect(shadows.allSatisfy { $0.clips?.last?.evenOdd == true && $0.clips?.last?.path.hasPrefix("M-100000") == true })
    }

    private func render<V: View>(_ view: V, width: CGFloat = 100) -> _HeadlessSnapshot {
        _HeadlessRenderer(rootView: AnyView(view), width: width, height: nil, scale: 2, safeArea: EdgeInsets()).render()
    }

    @Test
    func aStrokedPathCarriesItsOutline() throws {
        let snapshot = render(
            Path { path in
                path.move(to: CGPoint(x: 0, y: 10))
                path.addLine(to: CGPoint(x: 40, y: 10))
            }
            .stroke(Color.red, lineWidth: 4)
            .frame(width: 40, height: 20)
            .padding(.leading, 30)
        )
        let fill = try #require(snapshot.items.first { $0.kind == .fill })
        #expect(fill.outline == .path)
        #expect(fill.color?.red == 1)
        let data = try #require(fill.path)
        #expect(data.hasPrefix("M"))
        // In the snapshot's coordinates: the frame is centred in 100, after 30 of padding.
        #expect(data.contains("Z"))
        let numbers = data.split(whereSeparator: { " MLQCZ".contains($0) }).compactMap { Double($0) }
        let xs = stride(from: 0, to: numbers.count, by: 2).map { numbers[$0] }
        let ys = stride(from: 1, to: numbers.count, by: 2).map { numbers[$0] }
        #expect(xs.max()! - xs.min()! == 40)
        #expect(ys.max()! - ys.min()! == 4)
        #expect(ys.min()! == 8)
    }

    @Test
    func anEllipseInAPathIsDrawnWhereThePathHasIt() throws {
        let snapshot = render(
            Path(ellipseIn: CGRect(x: 10, y: 4, width: 6, height: 6)).fill(Color.red).frame(width: 100, height: 40)
        )
        let fill = try #require(snapshot.items.first { $0.kind == .fill })
        #expect(fill.outline == .ellipse)
        #expect(fill.frame == [10, 4, 6, 6])
    }

    @Test
    func aPlatformsSystemColorFollowsTheColorScheme() throws {
        let gray = try #require(Color(platformSystemName: "systemGray5"))
        let light = try #require(render(gray.frame(height: 10)).items.first { $0.kind == .fill }?.color)
        let dark = try #require(render(gray.frame(height: 10).environment(\.colorScheme, .dark)).items.first { $0.kind == .fill }?.color)
        #expect(light.red > 0.8 && dark.red < 0.3)
        #expect(Color(platformSystemName: "noSuchColor") == nil)
    }

    @Test
    func aLinearGradientIsDescribedInTheSnapshotsCoordinates() throws {
        let snapshot = render(
            VStack(spacing: 0) {
                Color.clear.frame(height: 10)
                Rectangle()
                    .fill(LinearGradient(colors: [.red, .blue], startPoint: .top, endPoint: .bottom))
                    .frame(width: 40, height: 20)
            }
        )
        let fill = try #require(snapshot.items.first { $0.gradient != nil })
        let gradient = try #require(fill.gradient)
        #expect(gradient.kind == .linear)
        #expect(gradient.stops.map(\.location) == [0, 1])
        #expect(gradient.stops.first?.color.red == 1)
        #expect(gradient.start == [50, 10])
        #expect(gradient.end == [50, 30])
    }

    @Test
    func aRadialGradientViewFillsItsFrame() throws {
        let snapshot = render(
            RadialGradient(colors: [.white, .black], center: .center, startRadius: 0, endRadius: 10)
                .frame(width: 20, height: 20)
        )
        let gradient = try #require(snapshot.items.compactMap(\.gradient).first)
        #expect(gradient.kind == .radial)
        #expect(gradient.center == [50, 10])
        #expect(gradient.endRadius == 10)
    }

    @Test
    func aClippedGradientIsTheClipShapeFilledWithIt() throws {
        // The display list folds a clip around a single fill into the fill's shape.
        let snapshot = render(
            LinearGradient(colors: [.red, .blue], startPoint: .top, endPoint: .bottom)
                .frame(width: 20, height: 20)
                .clipShape(.rect(cornerRadius: 4))
        )
        let fill = try #require(snapshot.items.first { $0.gradient != nil })
        // A continuous corner goes out as its path: a radius would not say its curve.
        #expect(fill.outline == .path)
        #expect(fill.path?.contains("C") == true)
        #expect(fill.clips == nil)
        #expect(fill.gradient?.start == [50, 0])
    }

    @Test
    func aClipIsCarriedByEverythingItClips() throws {
        let snapshot = render(
            VStack(spacing: 0) {
                Color.red.frame(height: 10)
                Color.blue.frame(height: 10)
            }
            .frame(width: 20)
            .clipShape(Circle())
        )
        let fills = snapshot.items.filter { $0.kind == .fill }
        #expect(fills.count == 2)
        for fill in fills {
            let clip = try #require(fill.clips?.first)
            let numbers = clip.path.split(whereSeparator: { " MLQCZ".contains($0) }).compactMap { Double($0) }
            let xs = stride(from: 0, to: numbers.count, by: 2).map { numbers[$0] }
            #expect(xs.min() == 40 && xs.max() == 60)
        }
    }

    @Test
    func anEvenOddFillSaysSo() throws {
        let snapshot = render(
            Path { path in
                path.addRect(CGRect(x: 0, y: 0, width: 20, height: 20))
                path.addRect(CGRect(x: 5, y: 5, width: 10, height: 10))
            }
            .fill(Color.green, style: FillStyle(eoFill: true))
            .frame(width: 20, height: 20)
        )
        let fill = try #require(snapshot.items.first { $0.kind == .fill })
        #expect(fill.outline == .path)
        #expect(fill.evenOdd == true)
    }

    @Test
    func aShadowIsCastUnderWhatItShadows() throws {
        let snapshot = render(
            Circle()
                .fill(Color.white)
                .frame(width: 20, height: 20)
                .shadow(color: Color.black.opacity(0.5), radius: 4, x: 1, y: 3)
        )
        let fills = snapshot.items.filter { $0.kind == .fill }
        #expect(fills.count == 2)
        let shadow = try #require(fills.first?.shadow)
        #expect(fills.last?.shadow == nil)
        #expect(fills.first?.outline == .ellipse && fills.first?.frame == fills.last?.frame)
        #expect(shadow.radius == 4 && shadow.offset == [1, 3])
        #expect(abs(shadow.color.alpha - 0.5) < 0.01)
    }

    @Test
    func theSlidersThumbSitsAtItsValueOverATintedTrack() throws {
        let snapshot = render(
            Slider(value: .constant(0.5)).tint(Color(red: 1, green: 0, blue: 0)).frame(width: 128),
            width: 128
        )
        let thumb = try #require(snapshot.items.first { $0.outline == .ellipse && $0.shadow == nil })
        #expect(thumb.frame[2] == 27 && thumb.frame[0] + 13.5 == 64)
        let tinted = try #require(snapshot.items.first { $0.color?.red == 1 && $0.color?.green == 0 })
        // The track a point in from the control's ends (as the oracle's UISlider), tinted to the thumb.
        #expect(tinted.frame[0] == 1 && tinted.frame[2] == 63 && tinted.frame[3] == 4)
    }

    @Test
    func aSegmentedPickerPlatesItsSelectedSegment() throws {
        enum Choice: Hashable { case a, b }
        let snapshot = render(
            Picker("Choice", selection: .constant(Choice.b)) {
                Text("A").tag(Choice.a)
                Text("B").tag(Choice.b)
            }
            .pickerStyle(.segmented)
            .labelsHidden(),
            width: 200
        )
        let plate = try #require(snapshot.items.first {
            $0.color?.red == 1 && $0.color?.green == 1 && $0.color?.blue == 1 && $0.shadow == nil
        })
        // Two segments of 99.5 a point apart, starting on the point below (the second at 100,
        // ending at 200); the control laid out 31 tall, its track 32.
        #expect(plate.frame == [102, 2, 96, 28])
        #expect(snapshot.height == 31)
        let b = try #require(snapshot.items.first { $0.text == "B" })
        #expect(b.glyphs?.first?.weight == Font.Weight.medium.value)
        #expect(snapshot.items.first { $0.text == "A" }?.glyphs?.first?.weight == 0)
    }

    @Test
    func aContinuousCornerLeavesItsEdgeWhereTheOracleDoes() {
        // Unsqueezed, the transition begins 1.795 radii from the vertex
        // (LabProbes.CornerProbe, oracle run 49957679281).
        var elements: [Path.Element] = []
        Path(roundedRect: CGRect(x: 0, y: 0, width: 100, height: 100), cornerRadius: 10).forEach { elements.append($0) }
        guard elements.count > 2, case let .line(to: start) = elements[1], case let .curve(to: arcStart, _, _) = elements[2] else {
            Issue.record("expected a line then curves, got \(elements)")
            return
        }
        #expect(abs(start.x - 100) < 1e-9 && abs(start.y - (100 - 17.9516)) < 1e-9)
        #expect(abs(arcStart.x - (100 - 0.7778)) < 1e-9 && abs(arcStart.y - (100 - 6.3268)) < 1e-9)
        // Circular corners are left to OpenRenderBox.
        var circular: [Path.Element] = []
        Path(roundedRect: CGRect(x: 0, y: 0, width: 100, height: 100), cornerRadius: 10, style: .circular).forEach { circular.append($0) }
        if circular.count > 1, case let .line(to: p) = circular[1] { #expect(abs(p.y - 90) < 1e-9) }
    }

    @Test
    func aRoundedRectAppendedToAPathIsTheOneSwiftUIPrints() {
        // BoardView's cells (`path.addPath(Path(roundedRect: cell, cornerRadius: 10))`): SwiftUI prints
        // the corner leaving its edge 1.52866 radii from the vertex (SWIFTUI_PRINT_TREE, oracle run
        // 49976586837), not where a rounded rectangle drawn alone leaves it.
        var path = Path(CGRect(x: 0, y: 0, width: 1, height: 1))
        path.addPath(Path(roundedRect: CGRect(x: 0, y: 0, width: 100, height: 100), cornerRadius: 10))
        var elements: [Path.Element] = []
        path.forEach { elements.append($0) }
        let lines = elements.compactMap { element -> CGPoint? in
            if case let .line(to: p) = element { return p }
            return nil
        }
        #expect(lines.contains { abs($0.x - 100) < 1e-4 && abs($0.y - (100 - 15.28665)) < 1e-4 })
    }

    @Test
    func segmentsSplitTheirControlAsTheOracleDoes() throws {
        // TimingCurves' picker: 362 points, four segments of 89, 90, 89 and 91 on the oracle.
        let snapshot = render(
            Picker("Curve", selection: .constant(2)) {
                ForEach(0 ..< 4, id: \.self) { Text("\($0)").tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden(),
            width: 362
        )
        let plate = try #require(snapshot.items.first {
            $0.color?.red == 1 && $0.color?.green == 1 && $0.color?.blue == 1 && $0.shadow == nil
        })
        #expect(plate.frame == [183, 2, 85, 28])
    }

    @Test
    func aFittingHeightRoundedUpIsWhatTheViewIsLaidOutAt() {
        func layout(roundingUp: Bool) -> [[CGFloat]] {
            let renderer = _HeadlessRenderer(rootView: AnyView(
                VStack(spacing: 6) {
                    Color(red: 1, green: 0, blue: 0).frame(height: 19.666666666666664)
                    GeometryReader { _ in Color(red: 0, green: 1, blue: 0) }
                }
            ), width: 100, scale: 3)
            renderer.roundsFittingHeightUp = roundingUp
            return renderer.render().items.map(\.frame)
        }
        // The reader's ideal height is 10: 35.67 fits, laid out at 36 the reader takes the rest.
        #expect(layout(roundingUp: false).last?[3] == 10)
        #expect(abs((layout(roundingUp: true).last?[3] ?? 0) - 10.333333333333336) < 0.001)
    }

    /// A text turned, scaled or mirrored says how it is placed; one only moved does not.
    @Test
    func aTurnedTextSaysHowItIsPlaced() throws {
        func placement(_ view: some View) -> _HeadlessSnapshot.Placement? {
            _HeadlessRenderer(rootView: AnyView(view), width: 200, height: 100, scale: 1).render().items.first { $0.kind == .text }?.placement
        }
        #expect(placement(Text("Lab").offset(x: 5)) == nil)
        let turned = try #require(placement(Text("Lab").rotationEffect(.degrees(180))))
        #expect(abs(turned.matrix[0] + 1) < 1e-6 && abs(turned.matrix[3] + 1) < 1e-6)
        let scaled = try #require(placement(Text("Lab").scaleEffect(2)))
        #expect(scaled.matrix[0] == 2 && scaled.matrix[1] == 0)
    }

    /// A square rounded by half its side is a circle: every point of its outline is a radius from the middle.
    @Test
    func aSquareRoundedByHalfItsSideIsACircle() throws {
        let view = Color(red: 1, green: 0, blue: 0).frame(width: 80, height: 80).clipShape(RoundedRectangle(cornerRadius: 40))
        let items = _HeadlessRenderer(rootView: AnyView(view), width: 80, height: 80, scale: 1).render().items
        let outlines: [String] = items.compactMap { item in item.clips?.first?.path ?? item.path }
        let path: String = try #require(outlines.first)
        let numbers = path.split { !"0123456789.-e".contains($0) }.compactMap { Double($0) }
        let points = stride(from: 0, to: numbers.count - 1, by: 2).map { (numbers[$0] - 40, numbers[$0 + 1] - 40) }
        #expect(points.count > 20)
        // A curve's ends are on the circle, its control points out of it by at most √(1 + 0.2767²).
        let distances = points.map { ($0.0 * $0.0 + $0.1 * $0.1).squareRoot() }
        #expect(distances.allSatisfy { $0 > 39.99 && $0 < 41.51 })
    }

    /// A mask is drawn after what it masks, both by themselves: only where it covers does that show (`CGBlendMode`'s
    /// destination in). It is there even where the mask draws nothing.
    @Test
    func aMaskIsWhatItsContentShowsThrough() throws {
        func items(_ mask: some View) -> [_HeadlessSnapshot.Item] {
            let view = Color(red: 1, green: 0, blue: 0).frame(width: 80, height: 80).mask { mask }
            return _HeadlessRenderer(rootView: AnyView(view), width: 100, height: 100, scale: 1).render().items
        }
        let fade = items(LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom))
        #expect(fade.map { $0.blends?.map(\.mode) } == [[0], [0, 22], [0, 22]])
        #expect(Set(fade.compactMap { $0.blends?.first?.id }).count == 1)
        #expect(fade.last?.gradient != nil && fade.last?.frame == [10, 10, 80, 80])
        #expect(fade[1].opacity == 0 && fade[1].frame[2] >= 80)
        #expect(items(Color.black.frame(width: 10, height: 10)).last?.frame == [45, 45, 10, 10])
    }

    /// motu's recording of Crypro, run 52137570800: a button's icon and ring glow over its own fill, as what a shadow
    /// is on casts it piece by piece; in one compositing group, or one clip, it is cast as one.
    @Test
    func aShadowIsCastByEachThingOnWhatIsUnderIt() {
        func shadows(_ view: some View) -> [Bool] {
            _HeadlessRenderer(rootView: AnyView(view.shadow(color: .green, radius: 5)), width: 100, height: 100).render().items.map { $0.shadow != nil }
        }
        let button = Color.black.frame(width: 10, height: 10).padding().background(Color.white)
        #expect(shadows(button) == [true, false, true, false])
        #expect(shadows(button.compositingGroup()) == [true, true, false, false])
        #expect(shadows(button.clipShape(Circle())) == [true, true, false, false])
    }
}
// MARK: - UIKit's system colours

@MainActor
struct HeadlessSystemColorTests {
    @Test(arguments: [
        ("systemRed", [255, 59, 48, 255]), ("placeholderText", [60, 60, 67, 77]), ("systemFill", [120, 120, 128, 51]),
        ("systemBackground", [255, 255, 255, 255]), ("systemGroupedBackground", [242, 242, 247, 255]),
        ("secondarySystemGroupedBackground", [255, 255, 255, 255]), ("separator", [60, 60, 67, 74]),
        ("systemGray6", [242, 242, 247, 255]),
    ] as [(String, [Int])])
    func isTheEnginesOwn(name: String, components: [Int]) throws {
        let c = try #require(Color(_headlessSystem: name))._headlessComponents
        #expect([c.red, c.green, c.blue, c.alpha].map { Int(($0 * 255).rounded()) } == components)
    }

    @Test
    func aNameThatIsNoSystemColourGivesNone() {
        #expect(Color(_headlessSystem: "systemPlaid") == nil)
    }
}
#endif
