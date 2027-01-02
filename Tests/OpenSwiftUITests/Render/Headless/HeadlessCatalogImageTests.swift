//
//  HeadlessCatalogImageTests.swift
//  OpenSwiftUITests

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) import OpenSwiftUI
import Testing

/// A catalog in a temporary directory, as Apple's Asset Catalog Format Reference lays one out, named
/// to the engine by OPENSWIFTUI_ASSET_CATALOGS.
private enum Catalog {
    static let root: URL = {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("catalog-images-\(getpid())/Assets.xcassets")
        // A PNG's signature and IHDR: all the engine reads of it.
        func png(_ width: UInt32, _ height: UInt32) -> Data {
            var d = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 13, 0x49, 0x48, 0x44, 0x52])
            for v in [width, height] { withUnsafeBytes(of: v.bigEndian) { d.append(contentsOf: $0) } }
            d.append(contentsOf: [8, 6, 0, 0, 0, 0, 0, 0, 0])
            return d
        }
        func set(_ name: String, _ json: String, files: [String: Data]) {
            let dir = root.appendingPathComponent("Pets/\(name).imageset")
            try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try! json.write(to: dir.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
            for (file, data) in files { try! data.write(to: dir.appendingPathComponent(file)) }
        }
        set("catalog_dog", """
        {"images":[{"idiom":"universal","scale":"1x"},
          {"filename":"dog@2x.png","idiom":"universal","scale":"2x"},
          {"filename":"dog@3x.png","idiom":"universal","scale":"3x"}],"info":{"version":1,"author":"xcode"}}
        """, files: ["dog@2x.png": png(60, 40), "dog@3x.png": png(90, 60)])
        set("catalog_pin", """
        {"images":[{"filename":"pin.png","idiom":"universal","scale":"2x"}],
         "properties":{"template-rendering-intent":"template"},"info":{"version":1,"author":"xcode"}}
        """, files: ["pin.png": png(40, 40)])
        set("catalog_chart", """
        {"images":[{"filename":"chart.svg","idiom":"universal","scale":"1x"},{"idiom":"universal","scale":"3x"}],"info":{"version":1,"author":"xcode"}}
        """, files: ["chart.svg": Data("<svg stroke-width=\"9\" width=\"24\" height=\"18px\" viewBox=\"0 0 48 36\"><path d=\"M0 0H48V36Z\"/></svg>".utf8)])
        let symbol = root.appendingPathComponent("Pets/catalog.crate.symbolset")
        try! FileManager.default.createDirectory(at: symbol, withIntermediateDirectories: true)
        try! """
        <svg version="1.1" width="3300" height="2200"><g id="Guides">
          <line id="left-margin-Regular-S" x1="1400" x2="1400" y1="600" y2="720"/>
          <line id="right-margin-Regular-S" x1="1500" x2="1500" y1="600" y2="720"/></g>
         <g id="Symbols"><g id="Regular-S" transform="matrix(1 0 0 1 1400 696)">
          <path d="M10-60L90-60L90 20L10 20ZM30-40L70-40L70 0L30 0Z"/></g></g></svg>
        """.write(to: symbol.appendingPathComponent("crate.svg"), atomically: true, encoding: .utf8)
        // The same, saved again by a drawing program: every point on the page, the guides paths, a group scaled.
        let again = root.appendingPathComponent("Pets/catalog.again.symbolset")
        try! FileManager.default.createDirectory(at: again, withIntermediateDirectories: true)
        try! """
        <svg version="1.1" viewBox="0 0 3300 2200"><g id="Guides"><path id="Baseline-M" d="M263,1126L3036,1126"/>
          <path id="left-margin" d="M1400,1030L1400,1150"/><path id="right-margin" d="M1500,1030L1500,1150"/></g>
         <g id="Symbols"><g id="Regular-M" transform="matrix(2,0,0,2,-1400,-1126)">
          <g><path d="M1405,1096L1445,1096L1445,1136L1405,1136Z"/></g></g></g></svg>
        """.write(to: again.appendingPathComponent("again.svg"), atomically: true, encoding: .utf8)
        // As Xcode writes "Any, Light, Dark": three entries, white, black and red.
        let color = root.appendingPathComponent("Pets/catalog_ink.colorset")
        try! FileManager.default.createDirectory(at: color, withIntermediateDirectories: true)
        let entries = [("", 1, 1), ("light", 0, 0), ("dark", 1, 0)].map { name, red, other in
            let appearance = name.isEmpty ? "" : "\"appearances\":[{\"appearance\":\"luminosity\",\"value\":\"\(name)\"}],"
            return "{\(appearance)\"idiom\":\"universal\",\"color\":{\"color-space\":\"srgb\",\"components\":{\"red\":\"\(red).000\",\"green\":\"\(other).000\",\"blue\":\"\(other).000\",\"alpha\":\"1.000\"}}}"
        }
        try! "{\"colors\":[\(entries.joined(separator: ","))]}".write(to: color.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
        setenv("OPENSWIFTUI_ASSET_CATALOGS", root.path, 1)
        return root
    }()
}

// The headless host runs a whole view graph: OpenAttributeGraph cannot yet.
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessCatalogImageTests {
    /// As iOS reads them (motu's recordings of Wiggles and Expenso, run 51371440023).
    @Test
    func aPicturesNameIsNotReadWithOtherText() {
        _ = Catalog.root
        let renderer = _HeadlessRenderer(rootView: AnyView(VStack {
            Button {} label: { Image("catalog_dog"); Text("Dog") }
            Button {} label: { Image("catalog_dog") }
            Button {} label: { Image("catalog_dog", label: Text("A dog")); Text("Rex") }
            Button {} label: { Image(systemName: "star"); Text("Star") }
        }), width: 200, scale: 3)
        renderer.enableAccessibility()
        _ = renderer.render()
        #expect(renderer.accessibilityNodes().map(\.label) == ["Dog", "catalog_dog", "A dog, Rex", "Star"])
    }

    private func images<V: View>(_ view: V, scale: CGFloat = 3) -> [_HeadlessSnapshot.Item] {
        _ = Catalog.root
        return _HeadlessRenderer(rootView: AnyView(view), width: 200, scale: scale).render().items.filter { $0.kind == .image }
    }

    /// Colours are multiplied as they are written, a picture's pixels as they are drawn (motu's Sixteenths, run 53249008169).
    @Test
    func aMultipliedColorTonesAPicture() throws {
        let half = Color(red: 0.5, green: 0.5, blue: 0.5)
        let tone = try #require(images(Image("catalog_dog").colorMultiply(half)).first?.tone)
        #expect([tone[0], tone[6], tone[12], tone[18]] == [0.5, 0.5, 0.5, 1])
        // One after another, as one.
        let twice = try #require(images(Image("catalog_dog").colorMultiply(half).colorMultiply(half)).first?.tone)
        #expect([twice[0], twice[6], twice[12], twice[18]] == [0.25, 0.25, 0.25, 1])
        let orange = Rectangle().fill(Color(red: 1, green: 149 / 255, blue: 0)).frame(width: 20, height: 20).colorMultiply(half)
        let fill = try #require(_HeadlessRenderer(rootView: AnyView(orange), width: 200, scale: 3).render().items.compactMap(\.color).first)
        #expect([fill.red, fill.green, fill.blue].map { Int(($0 * 255).rounded(.down)) } == [127, 74, 0])
    }

    /// An app's own symbol is as large as its type says: at 100 points, small, its drawing is the template's own size.
    @Test
    func anAppsOwnSymbolIsDrawnFromItsTemplate() throws {
        _ = Catalog.root
        let view = Image("catalog.crate").font(.system(size: 100)).imageScale(.small)
        let image = try #require(_HeadlessRenderer(rootView: AnyView(view), width: 200, scale: 1).render().items.first { $0.symbol == "catalog.crate" })
        #expect(image.frame[2] == 80)
        #expect(image.frame[3] == 80)
        let again = Image("catalog.again").font(.system(size: 100)).imageScale(.medium)
        let drawn = try #require(_HeadlessRenderer(rootView: AnyView(again), width: 200, scale: 1).render().items.first { $0.symbol == "catalog.again" })
        // A hundred wide between its margins, in the middle of 200.
        #expect(drawn.frame == [60, 0, 80, 80])
    }

    @Test
    func aCatalogImageIsTheSizeOfItsFileAtTheDisplaysScale() throws {
        let three = try #require(images(Image("catalog_dog")).first)
        #expect(three.frame[2] == 30 && three.frame[3] == 20)
        #expect(three.image?.hasSuffix("catalog_dog.imageset/dog@3x.png") == true)
        // No 1x file: the nearest larger scale, at its own size in points.
        let one = try #require(images(Image("catalog_dog"), scale: 1).first)
        #expect(one.frame[2] == 30 && one.frame[3] == 20)
        #expect(one.image?.hasSuffix("dog@2x.png") == true)
    }

    @Test
    func aResourceIsItsCatalogsAsset() throws {
        let item = try #require(images(Image(ImageResource(name: "catalog_dog", bundle: .main))).first)
        #expect(item.frame[2] == 30 && item.image?.hasSuffix("dog@3x.png") == true)
    }

    /// A picture an app draws itself (XiaoWaiStudio's business card).
    @Test
    func aCanvasDrawsACatalogImage() throws {
        let shown = images(Canvas { context, size in context.draw(Image("catalog_dog").resizable(), in: CGRect(x: 10, y: 20, width: 40, height: 30)) }.frame(width: 100, height: 100))
        let image = try #require(shown.first)
        #expect(image.image != nil && image.frame[2] == 40 && image.frame[3] == 30)
    }

    @Test
    func aResizableCatalogImageFillsItsFrame() throws {
        let item = try #require(images(Image("catalog_dog").resizable().frame(width: 100, height: 100)).first)
        #expect(item.frame[2] == 100 && item.frame[3] == 100)
        #expect(item.color == nil)
        // Filling a square, the 3:2 image is as tall as the square, wider than it.
        let fill = try #require(images(Image("catalog_dog").resizable().scaledToFill().frame(width: 100, height: 100)).first)
        #expect(fill.frame[3] == 100 && abs(fill.frame[2] - 150) < 0.5)
    }

    /// Oracle: rick-and-morty-app's characters (ios-apps run 51857508525), 185 by 185, 8 points apart.
    @Test
    func aPictureFillsAGridsColumnThatOffersNoHeight() throws {
        let columns = Array(repeating: GridItem(.flexible()), count: 2)
        let grid = ScrollView { LazyVGrid(columns: columns) { ForEach(0 ..< 4) { _ in Color.red.scaledToFill() } }.frame(width: 378) }
        let cells = _HeadlessRenderer(rootView: AnyView(grid), width: 402, height: 800).render().items.filter { $0.kind == .fill && $0.frame[2] == 185 }.map(\.frame)
        #expect(cells.count == 4)
        #expect(cells.allSatisfy { $0[3] == 185 })
        #expect(Set(cells.map { $0[1] - cells[0][1] }) == [0, 193])
        // Nothing between texts, as iOS's own cases have it.
        let texts = _HeadlessRenderer(rootView: AnyView(LazyVGrid(columns: columns) { Text("A"); Text("B"); Text("C") }), width: 402, height: 800).render().items.filter { $0.text != nil }
        #expect(texts.count == 3 && abs(texts[2].frame[1] - texts[0].frame[1] - texts[0].frame[3]) < 1)
    }

    @Test
    func aFolderNamespacesNothingUnlessAsked() throws {
        // `Pets` provides no namespace: the set is found by its own name.
        #expect(images(Image("catalog_pin")).count == 1)
    }

    @Test
    func aTemplateImageIsDrawnInTheForegroundColor() throws {
        let item = try #require(images(Image("catalog_pin").foregroundColor(.red)).first)
        #expect(item.color != nil)
        let original = try #require(images(Image("catalog_pin").renderingMode(.original)).first)
        #expect(original.color == nil)
    }

    @Test
    func anSVGIsTheSizeItsRootSays() throws {
        let item = try #require(images(Image("catalog_chart")).first)
        #expect(item.frame[2] == 24 && item.frame[3] == 18)
        #expect(item.image?.hasSuffix("chart.svg") == true)
    }

    @Test
    func aColorsLightAppearanceIsDrawnBeforeTheOneWithoutAny() throws {
        _ = Catalog.root
        func ink(_ scheme: ColorScheme) throws -> [Double] {
            var environment = EnvironmentValues()
            environment.colorScheme = scheme
            let c = Color("catalog_ink").resolve(in: environment)
            return [Double(c.red), Double(c.green)]
        }
        #expect(try ink(.light) == [0, 0])
        #expect(try ink(.dark) == [1, 0])
    }

    @Test
    func aMissingImageIsNotACatalogFile() {
        #expect(images(Image("catalog_none")).allSatisfy { $0.image == nil })
    }
}
#endif
