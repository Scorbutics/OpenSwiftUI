//
//  HeadlessSymbolTests.swift
//  OpenSwiftUITests

#if !canImport(CoreGraphics)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) import OpenSwiftUI
import Testing

@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessSymbolTests {
    /// A square drawn as a diamond, measured 20×18 at 17 points, large: its baseline 14 down, its glyph
    /// 16×16 inset by 2 and 1.
    private static let table: HeadlessSymbols.Table = {
        let json = """
        {"symbols": {"probe.square": {
          "label": "Probe",
          "viewBox": [0, 0, 10, 10],
          "path": "M5 0 L10 5 L5 10 L0 5 Z",
          "sizes": [{"pointSize": 17, "weight": 0, "scale": "large",
                     "width": 20, "height": 18, "baseline": 14, "capHeight": 12,
                     "drawn": [2, 1, 16, 16]}]
        }}}
        """
        return try! HeadlessSymbols.Table(json: Data(json.utf8))
    }()

    private func renderer<V: View>(_ view: V, width: CGFloat = 100) -> _HeadlessRenderer {
        HeadlessSymbols.table = Self.table
        let renderer = _HeadlessRenderer(rootView: AnyView(view), width: width, height: nil, scale: 2, safeArea: EdgeInsets())
        renderer.enableAccessibility()
        return renderer
    }

    @Test
    func aSymbolInATextIsDrawnWhereItsLetterIs() throws {
        let page = renderer(HStack(spacing: 0) {
            Text(Image(systemName: "probe.square")).imageScale(.large)
            Text("a \(Image(systemName: "probe.square"))").imageScale(.large)
        }.font(.system(size: 17)).foregroundStyle(Color(red: 1, green: 0, blue: 0)))
        let items = page.render().items, symbols = items.filter { $0.symbol == "probe.square" }
        #expect(symbols.count == 2 && symbols.allSatisfy { $0.color?.red == 1 && $0.frame[2] == 16 })
        let texts = items.filter { $0.kind == .text }
        #expect(texts.map { $0.frame[2] }.first == 20)
        // After the letter and the space, and never as a missing letter.
        #expect(symbols[1].frame[0] > texts[1].frame[0] + 10)
        #expect(!texts.contains { ($0.glyphs ?? []).contains { $0.text.contains("\u{FFFC}") } })
    }

    /// CruiseControl's pencil.circle.fill (motu's ios-apps run 52720735771): in its own colours, a symbol in a filled
    /// shape is white on it, and the shape in the foreground's.
    @Test
    func aMulticolorSymbolIsWhiteOnItsShape() throws {
        let json = """
        {"symbols": {"probe.circle.fill": {
          "label": "Probe", "viewBox": [0, 0, 10, 10],
          "path": "M0 0 L10 0 L10 10 L0 10 Z M4 4 L4 6 L6 6 L6 4 Z",
          "sizes": [{"pointSize": 17, "weight": 0, "scale": "medium", "width": 20, "height": 20, "baseline": 16, "capHeight": 12}]
        }}}
        """
        let view = Image(systemName: "probe.circle.fill").symbolRenderingMode(.multicolor).foregroundColor(Color(red: 0, green: 0, blue: 1))
        _ = renderer(view)
        HeadlessSymbols.table = try HeadlessSymbols.Table(json: Data(json.utf8))
        defer { HeadlessSymbols.table = Self.table }
        let page = _HeadlessRenderer(rootView: AnyView(view), width: 100, height: nil, scale: 2, safeArea: EdgeInsets())
        let colors = page.render().items.compactMap { $0.color }
        #expect(colors.map { [$0.red, $0.green, $0.blue, $0.alpha] } == [[0, 0, 1, 1], [1, 1, 1, 1]])
    }

    @Test
    func aSymbolIsLaidOutInItsMeasuredBoxAndDrawnInItsForeground() throws {
        let snapshot = renderer(
            Image(systemName: "probe.square")
                .imageScale(.large)
                .font(.system(size: 17))
                .foregroundStyle(Color(red: 1, green: 0, blue: 0))
        ).render()
        let symbol = try #require(snapshot.items.first { $0.symbol == "probe.square" })
        #expect(symbol.kind == .fill)
        #expect(symbol.outline == .path)
        // Laid out 20 wide, centred in 100; framed by its glyph.
        #expect(symbol.frame == [42, 1, 16, 16])
        #expect(symbol.color?.red == 1 && symbol.color?.green == 0)
        // The diamond spans the box.
        let numbers = try #require(symbol.path).split(whereSeparator: { " MLQCZ".contains($0) }).compactMap { Double($0) }
        let xs = stride(from: 0, to: numbers.count, by: 2).map { numbers[$0] }
        let ys = stride(from: 1, to: numbers.count, by: 2).map { numbers[$0] }
        #expect(xs.min() == 42 && xs.max() == 58)
        #expect(ys.min() == 1 && ys.max() == 17)
    }

    @Test
    func aSymbolScalesWithTheFontItIsSetIn() throws {
        let snapshot = renderer(
            Image(systemName: "probe.square").imageScale(.large).font(.system(size: 34))
        ).render()
        let symbol = try #require(snapshot.items.first { $0.symbol == "probe.square" })
        #expect(symbol.frame[2] == 32)
        #expect(symbol.frame[3] == 32)
    }

    @Test
    func aSymbolInAModifiedFontTakesTheEntryOfItsWeight() throws {
        HeadlessSymbols.table = Self.table
        let bold = """
        {"symbols": {"probe.square": {"viewBox": [0, 0, 10, 10], "path": "M0 0 L10 10 Z", "sizes": [
          {"pointSize": 17, "weight": 0, "scale": "medium", "width": 10, "height": 10, "baseline": 8, "capHeight": 6},
          {"pointSize": 17, "weight": 0.4, "scale": "medium", "width": 12, "height": 10, "baseline": 8, "capHeight": 6}]}}}
        """
        let table = try HeadlessSymbols.Table(json: Data(bold.utf8))
        let renderer = _HeadlessRenderer(
            rootView: AnyView(Image(systemName: "probe.square").font(.headline.weight(.bold))),
            width: 100, height: nil, scale: 2, safeArea: EdgeInsets()
        )
        HeadlessSymbols.table = table
        let symbol = try #require(renderer.render().items.first { $0.symbol == "probe.square" })
        #expect(symbol.frame[2] == 12)
    }

    @Test
    func aSymbolSitsOnTheBaselineItWasMeasuredAt() throws {
        let snapshot = renderer(
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Color.red.frame(width: 3, height: 3)
                Image(systemName: "probe.square").imageScale(.large)
            }
            .font(.system(size: 17))
        ).render()
        let symbol = try #require(snapshot.items.first { $0.symbol == "probe.square" })
        let marker = try #require(snapshot.items.first { $0.kind == .fill && $0.symbol == nil })
        // The marker's bottom (its baseline) is on the symbol's, 14 below the symbol's top.
        #expect(marker.frame[1] + marker.frame[3] == symbol.frame[1] - 1 + 14)
    }

    @Test
    func aSymbolIsReadByItsName() throws {
        let renderer = renderer(Image(systemName: "probe.square").imageScale(.large).font(.system(size: 17)))
        _ = renderer.render()
        let nodes = renderer.accessibilityNodes()
        #expect(nodes.map(\.label) == ["Probe"])
        #expect(nodes.first?.traits.contains("image") == true)
        // Framed by its glyph, as iOS frames a symbol's element.
        #expect(nodes.first?.frame == [42, 1, 16, 16])
    }

    @Test
    func aLabelIsOneElementFramedByItsIconAndTitle() throws {
        let colour = renderer(Label { Text("Hg") } icon: { Color.red.frame(width: 20, height: 20) }, width: 200)
        _ = colour.render()
        let symbol = renderer(Label { Text("Hg") } icon: { Image(systemName: "probe.square").imageScale(.large) }.font(.system(size: 17)), width: 200)
        _ = symbol.render()
        let a = colour.accessibilityNodes(), b = symbol.accessibilityNodes()
        #expect(a.map(\.label) == ["Hg"])
        #expect(b.map(\.label) == ["Hg"])
        #expect(a.first?.frame?[2] ?? 0 > 30)
        #expect(b.first?.frame?[2] ?? 0 > 30)
    }

    @Test
    func aSymbolTheTableDoesNotHaveIsEmpty() throws {
        let snapshot = renderer(Image(systemName: "not.in.the.table").imageScale(.large)).render()
        #expect(snapshot.items.allSatisfy { $0.symbol == nil })
    }

    /// A variant's names, the closest first (Harbour's `.symbolVariant(.slash)`, a tab's filled icon).
    @Test
    func aVariantIsLookedForByNameTheSlashFirst() {
        func names(_ name: String, _ variants: SymbolVariants) -> [String] {
            var environment = EnvironmentValues()
            environment.symbolVariants = variants
            return HeadlessSymbols.candidates(for: name, environment: environment)
        }
        #expect(names("network", .none) == ["network"])
        #expect(names("network", .slash).first == "network.slash")
        #expect(names("person", .circle.fill).prefix(3) == ["person.circle.fill", "person.circle", "person.fill"])
        #expect(names("bell.fill", .slash).first == "bell.slash.fill")
        #expect(names("bell.slash", .slash).first == "bell.slash")
    }

    /// A size reads alike by name and as a row, which the measured table has.
    /// A size other than the measured one is scaled from what was measured before rounding (motu's SymbolSizes probe, run
    /// 52700220153: `square` at 24 points is 25 tall, 24½ if 17's rounded height is scaled).
    @Test
    func anotherSizeIsScaledFromTheExactOne() throws {
        let square = try JSONDecoder().decode(HeadlessSymbols.Symbol.self, from: Data(#"""
        {"viewBox": [0, 0, 18, 18], "path": "M0 0 L18 0 L18 18 Z",
         "sizes": [[17, 0, "medium", 19.333, 17.333, 14.667, 11.74, 2, 1, 15.333, 15.333, 19.533, 17.633, 14.8]]}
        """#.utf8))
        let at17 = try #require(HeadlessSymbols.size(of: square, pointSize: 17, weight: 0, scale: .medium))
        let at24 = try #require(HeadlessSymbols.size(of: square, pointSize: 24, weight: 0, scale: .medium))
        #expect(at17.height == 17.333)
        #expect(abs(at24.width - 27.667) < 0.01 && abs(at24.height - 25) < 0.01 && abs(at24.baseline - 20.667) < 0.01, "\(at24)")
    }

    @Test
    func aSizeMayBeARow() throws {
        let named = #"{"pointSize": 17, "weight": 0.4, "scale": "small", "width": 10, "height": 11, "baseline": 8, "capHeight": 6, "drawn": [1, 2, 7, 5]}"#
        let row = #"[17, 0.4, "small", 10, 11, 8, 6, 1, 2, 7, 5, "estimated"]"#
        let sizes = try [named, row].map { try JSONDecoder().decode(HeadlessSymbols.Size.self, from: Data($0.utf8)) }
        #expect(sizes[0] == sizes[1])
    }

    /// A symbol a line is decoded when it is asked for, so one that is not a symbol only fails for itself; the
    /// same table laid out otherwise reads the same.
    @Test
    func aTableOfOneSymbolALineReadsEachWhenAskedFor() throws {
        let one = #"{"label":"One","viewBox":[0,0,24,24],"path":"M0 0 Z","sizes":[]}"#
        let lines = "{\n \"about\": \"a, {b}\",\n \"symbols\": {\n  \"one\": \(one),\n  \"bad\": {\"label\":1},\n  \"two.fill\": \(one)\n }\n}\n"
        var table = try HeadlessSymbols.Table(json: Data(lines.utf8))
        #expect(table["one"]?.label == "One")
        #expect(table["one"]?.viewBox == [0, 0, 24, 24])
        #expect(table["two.fill"]?.path == "M0 0 Z")
        #expect(table["bad"] == nil)
        #expect(table["about"] == nil)
        table["one"] = nil
        #expect(table["one"] == nil)

        let whole = try HeadlessSymbols.Table(json: Data("{\"symbols\":{\"one\":\(one),\n\"two\":\(one)}}".utf8))
        #expect(whole["one"]?.label == "One")
        #expect(whole["two"]?.label == "One")
        #expect(throws: (any Error).self) { try HeadlessSymbols.Table(json: Data("{}".utf8)) }
    }

    /// A filled circle and a symbol 17 in a box of 20, for what is drawn in place of another.
    private static let circles = try! HeadlessSymbols.Table(json: Data("""
    {"symbols": {
      "circle.fill": {"viewBox": [0, 0, 17, 17], "path": "M0 0 Q17 0 17 17 Z", "sizes": [[17, 0, "medium", 19.667, 19, 15.667, 11.74, 1.333, 1, 17, 17], [17, 0, "large", 25.667, 25.667, 19, 11.74, 2, 2, 21.667, 21.667]]},
      "star": {"viewBox": [0, 0, 17, 17], "path": "M0 0 L17 17 Z", "sizes": [[17, 0, "medium", 21, 20, 16, 11.74, 1, 1, 19, 18], [17, 0, "large", 26, 25, 19, 11.74, 2, 2, 22, 21]]}
    }}
    """.utf8))

    /// Shortcuts-Example-iOS14 (motu's ios-apps run 52749864338): beside two texts, a list label's icon is in their
    /// middle, and does not make the row taller.
    @Test
    func aListLabelsIconIsInTheMiddleOfAStack() throws {
        _ = renderer(Text(""))
        HeadlessSymbols.table = Self.circles
        defer { HeadlessSymbols.table = Self.table }
        let list = List { Label { VStack(alignment: .leading) { Text("Joe Bloggs"); Text("Artist").font(.caption) } } icon: { Image(systemName: "star") } }
        let r = _HeadlessRenderer(rootView: AnyView(list), width: 402, height: 874, scale: 3)
        let items = r.render().items
        let star = try #require(items.first { $0.symbol == "star" }).frame
        let texts = items.filter { $0.kind == .text }.map(\.frame)
        let middle = try #require(texts.map { $0[1] }.min()) + #require(texts.map { $0[1] + $0[3] }.max())
        #expect(abs(star[1] + star[3] / 2 - middle / 2) < 1.5, "\(star) \(texts)")
    }

    /// redactable-ios (the same run): a placeholder's text is a bar of 16 % of its colour, and its symbol a box.
    @Test
    func placeholdersAreBarsAndBoxes() throws {
        _ = renderer(Text(""))
        HeadlessSymbols.table = Self.circles
        defer { HeadlessSymbols.table = Self.table }
        let view = HStack { Image(systemName: "star"); Text("Placeholder") }.redacted(reason: .placeholder)
        let items = _HeadlessRenderer(rootView: AnyView(view), width: 402, height: nil, scale: 3).render().items
        let fills = items.filter { $0.kind == .fill }
        #expect(fills.count == 2 && fills.allSatisfy { abs(($0.color?.alpha ?? 0) - 0.16) < 0.01 }, "\(fills.map(\.color))")
        let box = try #require(fills.first { $0.symbol != nil })
        #expect(abs(box.frame[2] - 17) < 0.01 && abs(box.frame[3] - 17) < 0.01)
        #expect(box.path?.contains("Q") == false, "\(box.path ?? "none")")
    }
}
#endif
