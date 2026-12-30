//
//  AssetCatalogImage.swift
//  OpenSwiftUICore
//
//  Image(_:bundle:) where CoreUI is not linked (Linux): the image set read from the asset catalog's
//  source, as Apple's Asset Catalog Format Reference documents it (`<name>.imageset/Contents.json`).
//  Its bitmap is not decoded here: the image's size comes from the file's header, and whoever paints
//  the snapshot draws the file (``_HeadlessSnapshot/Item/image``).
//  New code, MIT.

#if !OPENSWIFTUI_LINK_COREUI
public import Foundation
@_spiOnly package import OpenRenderBoxShims
public import OpenCoreGraphicsShims

// MARK: - HeadlessBitmapContents

/// A catalog bitmap's file and its size in points, drawn by the snapshot's painter.
package final class HeadlessBitmapContents: VectorImageContents {
    package let name: String
    package let file: URL
    private let box: CGSize

    init(name: String, file: URL, size: CGSize) {
        self.name = name
        self.file = file
        self.box = size
        super.init()
    }

    override package var size: CGSize { box }

    override package var displayList: any ORBDisplayListContents {
        _openSwiftUIPlatformUnimplementedFailure()
    }

    override package func image(size: CGSize, imageScale: CGFloat, prefersMask: Bool) -> CGImage? {
        nil
    }
}

// MARK: - AssetImageSet

/// An image set's `Contents.json`: its files, each for an idiom, a scale and an appearance.
struct AssetImageSet {
    struct Entry {
        var file: URL
        var idiom: String
        /// 1, 2, 3; nil for a single-scale (vector) entry.
        var scale: CGFloat?
        var dark: Bool
        var light = false
        var other: Bool
    }

    var entries: [Entry]
    /// `template-rendering-intent`: `template` or `original`; nil when the set leaves it to the image.
    var renderingMode: Image.TemplateRenderingMode?

    init(entries: [Entry]) { self.entries = entries }

    init?(directory: URL) {
        guard let data = try? Data(contentsOf: directory.appendingPathComponent("Contents.json")),
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let images = json["images"] as? [[String: Any]]
        else { return nil }
        entries = images.compactMap { image in
            guard var name = image["filename"] as? String else { return nil }
            // A PDF is drawn from what the app's build made of it beside it: an SVG, or a picture three pixels to a point
            // when its paints are more than outlines.
            var scale = (image["scale"] as? String).flatMap { Double($0.dropLast()) }.map { CGFloat($0) }
            if (name as NSString).pathExtension.lowercased() == "pdf" {
                let isPicture = FileManager.default.fileExists(atPath: directory.appendingPathComponent(name + ".png").path)
                name += isPicture ? ".png" : ".svg"
                if isPicture { scale = 3 }
            }
            guard ["png", "jpg", "jpeg", "svg", "webp", "gif", "bmp"].contains((name as NSString).pathExtension.lowercased())
            else { return nil }
            let luminosity = (image["appearances"] as? [[String: Any]] ?? [])
                .first { $0["appearance"] as? String == "luminosity" }?["value"] as? String
            return Entry(
                file: directory.appendingPathComponent(name),
                idiom: image["idiom"] as? String ?? "universal",
                scale: scale,
                dark: luminosity == "dark",
                light: luminosity == "light",
                other: luminosity != nil && luminosity != "dark" && luminosity != "light"
            )
        }
        switch (json["properties"] as? [String: Any])?["template-rendering-intent"] as? String {
        case "template": renderingMode = .template
        case "original": renderingMode = .original
        default: renderingMode = nil
        }
        guard !entries.isEmpty else { return nil }
    }

    /// The entry the screen draws: the phone's idiom (or the universal one), the appearance's (the
    /// one without an appearance otherwise), and the display's scale, else the nearest larger, else
    /// the largest.
    func entry(scale: CGFloat, dark: Bool) -> Entry? {
        let phone = entries.filter { $0.idiom == "iphone" }
        let universal = entries.filter { $0.idiom == "universal" }
        let candidates = !phone.isEmpty ? phone : !universal.isEmpty ? universal : entries
        let appearance = candidates.filter { !$0.other && (dark ? $0.dark : $0.light) }
        let pool = appearance.isEmpty ? candidates.filter { !$0.other && !$0.dark && !$0.light } : appearance
        let sorted = pool.sorted { ($0.scale ?? 1) < ($1.scale ?? 1) }
        return sorted.first { ($0.scale ?? 1) == scale }
            ?? sorted.first { ($0.scale ?? 1) > scale }
            ?? sorted.last
    }
}

// MARK: - AssetCatalogImages

enum AssetCatalogImages {
    private static let cache = AtomicBox<[String: AssetImageSet?]>(wrappedValue: [:])

    static func imageSet(named name: String, bundle: Bundle?) -> AssetImageSet? {
        let key = "\(bundle?.bundlePath ?? "<main>")|\(name)"
        if let cached = cache.wrappedValue[key] { return cached }
        let result = AssetCatalogs.setDirectory(named: name, kind: "imageset", bundle: bundle) { AssetImageSet(directory: $0) }
        cache.access { $0[key] = result }
        return result
    }

    /// An image that is a file among the bundle's resources, not a catalog's: `name` with its extension, or a
    /// PNG's without it, in each scale the bundle has (`name@2x.png`). A path is that file.
    private static func looseFile(named name: String, bundle: Bundle) -> AssetImageSet? {
        let key = "\(bundle.bundlePath)|file|\(name)"
        if let cached = cache.wrappedValue[key] { return cached }
        let url = name.hasPrefix("/") ? URL(fileURLWithPath: name) : URL(fileURLWithPath: bundle.resourcePath ?? bundle.bundlePath).appendingPathComponent(name)
        let ext = url.pathExtension.isEmpty ? "png" : url.pathExtension
        let stem = url.pathExtension.isEmpty ? url.path : url.deletingPathExtension().path
        // A path that names one scale's file is of that scale, as UIKit reads it.
        let named = name.hasPrefix("/") ? [2, 3].first { stem.hasSuffix("@\($0)x") } : nil
        let entries = (named.map { [($0, "")] } ?? [(1, ""), (2, "@2x"), (3, "@3x")]).compactMap { scale, suffix -> AssetImageSet.Entry? in
            let file = URL(fileURLWithPath: "\(stem)\(suffix).\(ext)")
            guard FileManager.default.fileExists(atPath: file.path) else { return nil }
            return AssetImageSet.Entry(file: file, idiom: "universal", scale: CGFloat(scale), dark: false, other: false)
        }
        let result = entries.isEmpty ? nil : AssetImageSet(entries: entries)
        cache.access { $0[key] = result }
        return result
    }

    /// The size in points of the named image as a light screen of `scale` shows it.
    fileprivate static func size(name: String, bundle: Bundle, scale: CGFloat) -> CGSize? {
        guard let entry = (imageSet(named: name, bundle: bundle) ?? looseFile(named: name, bundle: bundle))?.entry(scale: scale, dark: false),
              let pixels = pixelSize(of: entry.file) else { return nil }
        return pixels * (1 / (entry.scale ?? 1))
    }

    /// Whether there is one, of a kind this platform draws or not.
    fileprivate static func exists(name: String, bundle: Bundle) -> Bool {
        if (imageSet(named: name, bundle: bundle) ?? looseFile(named: name, bundle: bundle)) != nil { return true }
        if AssetCatalogs.setDirectory(named: name, kind: "imageset", bundle: bundle, read: { $0 }) != nil { return true }
        return FileManager.default.fileExists(atPath: (bundle.resourcePath ?? bundle.bundlePath) + "/" + name)
    }

    /// The named image of `bundle`'s catalogs, nil when it has none (or none this platform can draw).
    static func resolve(
        name: String,
        bundle: Bundle,
        label: AccessibilityImageLabel?,
        decorative: Bool,
        in context: ImageResolutionContext
    ) -> Image.Resolved? {
        let environment = context.environment
        guard let set = imageSet(named: name, bundle: bundle) ?? looseFile(named: name, bundle: bundle),
              let entry = set.entry(scale: environment.displayScale, dark: environment.colorScheme == .dark),
              let pixels = pixelSize(of: entry.file)
        else { return nil }
        let scale = entry.scale ?? 1
        let contents = HeadlessBitmapContents(name: name, file: entry.file, size: pixels * (1 / scale))
        var image = GraphicsImage(
            contents: .vectorLayer(VectorImageLayer(contents)),
            scale: scale,
            unrotatedPixelSize: pixels,
            orientation: .up,
            isTemplate: environment.imageIsTemplate(renderingMode: set.renderingMode)
        )
        if environment.shouldRedactContent { image.redact(in: environment) }
        return Image.Resolved(
            image: image,
            decorative: decorative,
            label: label
        )
    }

    private static let sizes = AtomicBox<[URL: CGSize]>(wrappedValue: [:])

    /// A picture's width and height in pixels, read once for each file (as its set is).
    static func pixelSize(of file: URL) -> CGSize? {
        if let known = sizes.wrappedValue[file] { return known }
        let size = headerSize(of: file)
        if let size { sizes.access { $0[file] = size } }
        return size
    }

    private static func headerSize(of file: URL) -> CGSize? {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return nil }
        defer { try? handle.close() }
        guard let head = try? handle.read(upToCount: 64 * 1024) else { return nil }
        let b = [UInt8](head)
        func be(_ i: Int, _ n: Int) -> Int { (0 ..< n).reduce(0) { $0 << 8 | Int(b[i + $1]) } }
        // PNG: the signature, then IHDR's width and height.
        if b.count >= 24, b[0 ..< 8].elementsEqual([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) {
            return CGSize(width: be(16, 4), height: be(20, 4))
        }
        if file.pathExtension.lowercased() == "svg" { return svgSize(of: String(decoding: head, as: UTF8.self)) }
        func le(_ i: Int, _ n: Int) -> Int { (0 ..< n).reduce(0) { $0 | Int(b[i + $1]) << (8 * $1) } }
        // GIF: the screen's size.
        if b.count >= 10, b[0 ..< 4].elementsEqual(Array("GIF8".utf8)) { return CGSize(width: le(6, 2), height: le(8, 2)) }
        // WebP (iOS reads it since 14): its first chunk's, a lossy frame's, a lossless one's or the canvas's.
        if b.count >= 30, b[0 ..< 4].elementsEqual(Array("RIFF".utf8)), b[8 ..< 12].elementsEqual(Array("WEBP".utf8)) {
            switch String(decoding: b[12 ..< 16], as: UTF8.self) {
            case "VP8 ": return CGSize(width: le(26, 2) & 0x3FFF, height: le(28, 2) & 0x3FFF)
            case "VP8L": return CGSize(width: (le(21, 4) & 0x3FFF) + 1, height: (le(21, 4) >> 14 & 0x3FFF) + 1)
            case "VP8X": return CGSize(width: le(24, 3) + 1, height: le(27, 3) + 1)
            default: return nil
            }
        }
        // BMP: its height is below zero when its first row is the top one.
        if b.count >= 26, b[0 ..< 2].elementsEqual(Array("BM".utf8)) {
            return CGSize(width: le(18, 4), height: abs(Int(Int32(truncatingIfNeeded: le(22, 4)))))
        }
        // JPEG: the segments up to a start of frame (SOF0…SOF15 but DHT, JPG and DAC).
        guard b.count >= 4, b[0] == 0xFF, b[1] == 0xD8 else { return nil }
        var i = 2, isTurned = false
        while i + 9 < b.count {
            guard b[i] == 0xFF else { return nil }
            let marker = b[i + 1]
            if marker == 0xFF { i += 1; continue }
            let length = be(i + 2, 2)
            if (0xC0 ... 0xCF).contains(marker), ![0xC4, 0xC8, 0xCC].contains(marker) {
                let width = be(i + 7, 2), height = be(i + 5, 2)
                return isTurned ? CGSize(width: height, height: width) : CGSize(width: width, height: height)
            }
            if marker == 0xE1 { isTurned = isOnItsSide(b[min(i + 4, b.count) ..< min(i + 2 + length, b.count)]) }
            i += 2 + length
        }
        return nil
    }

    /// Whether an APP1 segment is an Exif one whose orientation is a quarter turn (5…8): the photo is shown
    /// with its sides exchanged, as whoever paints it turns it (motu's recording of swiftui-tab-bar, run
    /// 52295524309: a 507 by 1140 photo tagged 8 fills 370 points at 164.7 high).
    private static func isOnItsSide(_ segment: ArraySlice<UInt8>) -> Bool {
        let b = Array(segment)
        guard b.count >= 14, b[0 ..< 6].elementsEqual([0x45, 0x78, 0x69, 0x66, 0, 0]) else { return false }
        let isLittle = b[6] == 0x49
        func number(_ i: Int, _ n: Int) -> Int? {
            guard i >= 0, i + n <= b.count else { return nil }
            return (0 ..< n).reduce(0) { $0 << 8 | Int(b[i + (isLittle ? n - 1 - $1 : $1)]) }
        }
        guard let first = number(10, 4), let count = number(6 + first, 2) else { return false }
        for entry in 0 ..< count {
            let at = 6 + first + 2 + entry * 12
            guard let tag = number(at, 2) else { return false }
            if tag == 0x0112 { return (5 ... 8).contains(number(at + 8, 2) ?? 1) }
        }
        return false
    }

    /// An SVG's width and height in user units (CSS pixels, a point each), from its root's `width` and
    /// `height`, else its `viewBox`.
    static func svgSize(of text: String) -> CGSize? {
        guard let start = text.range(of: "<svg"), let end = text[start.upperBound...].firstIndex(of: ">") else { return nil }
        let root = text[start.upperBound ..< end]
        func attribute(_ name: String) -> Substring? {
            var rest = root
            while let found = rest.range(of: name) {
                let before = found.lowerBound > root.startIndex ? root[root.index(before: found.lowerBound)] : " "
                let after = root[found.upperBound...].drop { $0.isWhitespace }
                rest = root[found.upperBound...]
                guard before.isWhitespace, after.first == "=" else { continue }
                let value = after.dropFirst().drop { $0.isWhitespace }
                guard let quote = value.first, quote == "\"" || quote == "'" else { continue }
                return value.dropFirst().prefix { $0 != quote }
            }
            return nil
        }
        func length(_ name: String) -> CGFloat? {
            guard let value = attribute(name), !value.hasSuffix("%") else { return nil }
            return Double(value.prefix { $0.isNumber || $0 == "." }).map { CGFloat($0) }
        }
        let box = (attribute("viewBox") ?? "").split { $0 == " " || $0 == "," || $0.isNewline }.compactMap { Double($0) }
        guard let width = length("width") ?? (box.count == 4 ? CGFloat(box[2]) : nil),
              let height = length("height") ?? (box.count == 4 ? CGFloat(box[3]) : nil),
              width > 0, height > 0 else { return nil }
        return CGSize(width: width, height: height)
    }
}

/// An app's images by name, for what makes images of them outside SwiftUI.
@_spi(Headless)
public enum _HeadlessNamedImages {
    public static func size(_ name: String, bundle: Bundle?) -> CGSize? { AssetCatalogImages.size(name: name, bundle: bundle ?? .main, scale: 3) }
    public static func exists(_ name: String, bundle: Bundle?) -> Bool { AssetCatalogImages.exists(name: name, bundle: bundle ?? .main) }
}
#endif
