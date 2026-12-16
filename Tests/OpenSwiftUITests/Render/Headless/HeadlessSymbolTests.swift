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
    /// A square drawn as a diamond, measured 20×18 at 17 points, large: its baseline 14 down.
    private static let table: [String: HeadlessSymbols.Symbol] = {
        let json = """
        {"symbols": {"probe.square": {
          "label": "Probe",
          "viewBox": [0, 0, 10, 10],
          "path": "M5 0 L10 5 L5 10 L0 5 Z",
          "sizes": [{"pointSize": 17, "weight": 0, "scale": "large",
                     "width": 20, "height": 18, "baseline": 14, "capHeight": 12}]
        }}}
        """
        return try! JSONDecoder().decode(HeadlessSymbols.Table.self, from: Data(json.utf8)).symbols
    }()

    private func renderer<V: View>(_ view: V, width: CGFloat = 100) -> _HeadlessRenderer {
        HeadlessSymbols.table = Self.table
        let renderer = _HeadlessRenderer(rootView: AnyView(view), width: width, height: nil, scale: 2, safeArea: EdgeInsets())
        renderer.enableAccessibility()
        return renderer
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
        #expect(symbol.frame == [40, 0, 20, 18])
        #expect(symbol.color?.red == 1 && symbol.color?.green == 0)
        // The diamond spans the box.
        let numbers = try #require(symbol.path).split(whereSeparator: { " MLQCZ".contains($0) }).compactMap { Double($0) }
        let xs = stride(from: 0, to: numbers.count, by: 2).map { numbers[$0] }
        let ys = stride(from: 1, to: numbers.count, by: 2).map { numbers[$0] }
        #expect(xs.min() == 40 && xs.max() == 60)
        #expect(ys.min() == 0 && ys.max() == 18)
    }

    @Test
    func aSymbolScalesWithTheFontItIsSetIn() throws {
        let snapshot = renderer(
            Image(systemName: "probe.square").imageScale(.large).font(.system(size: 34))
        ).render()
        let symbol = try #require(snapshot.items.first { $0.symbol == "probe.square" })
        #expect(symbol.frame[2] == 40)
        #expect(symbol.frame[3] == 36)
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
        #expect(marker.frame[1] + marker.frame[3] == symbol.frame[1] + 14)
    }

    @Test
    func aSymbolIsReadByItsName() throws {
        let renderer = renderer(Image(systemName: "probe.square").imageScale(.large).font(.system(size: 17)))
        _ = renderer.render()
        let nodes = renderer.accessibilityNodes()
        #expect(nodes.map(\.label) == ["Probe"])
        #expect(nodes.first?.traits.contains("image") == true)
    }

    @Test
    func aSymbolTheTableDoesNotHaveIsEmpty() throws {
        let snapshot = renderer(Image(systemName: "not.in.the.table").imageScale(.large)).render()
        #expect(snapshot.items.allSatisfy { $0.symbol == nil })
    }
}
#endif
