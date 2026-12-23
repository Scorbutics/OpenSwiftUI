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
        setenv("OPENSWIFTUI_ASSET_CATALOGS", root.path, 1)
        return root
    }()
}

// The headless host runs a whole view graph: OpenAttributeGraph cannot yet.
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessCatalogImageTests {
    private func images<V: View>(_ view: V, scale: CGFloat = 3) -> [_HeadlessSnapshot.Item] {
        _ = Catalog.root
        return _HeadlessRenderer(rootView: AnyView(view), width: 200, scale: scale).render().items.filter { $0.kind == .image }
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

    @Test
    func aResizableCatalogImageFillsItsFrame() throws {
        let item = try #require(images(Image("catalog_dog").resizable().frame(width: 100, height: 100)).first)
        #expect(item.frame[2] == 100 && item.frame[3] == 100)
        #expect(item.color == nil)
        // Filling a square, the 3:2 image is as tall as the square, wider than it.
        let fill = try #require(images(Image("catalog_dog").resizable().scaledToFill().frame(width: 100, height: 100)).first)
        #expect(fill.frame[3] == 100 && abs(fill.frame[2] - 150) < 0.5)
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
    func aMissingImageIsNotACatalogFile() {
        #expect(images(Image("catalog_none")).allSatisfy { $0.image == nil })
    }
}
#endif
