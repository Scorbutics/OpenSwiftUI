//
//  AssetCatalogColor.swift
//  OpenSwiftUICore
//
//  Color(_:bundle:) where CoreUI is not linked (Linux): the color set read from the asset catalog's
//  source, as Apple's Asset Catalog Format Reference documents it (`<name>.colorset/Contents.json`).
//  New code, MIT.

#if !(canImport(Darwin) && OPENSWIFTUI_LINK_COREUI)
public import Foundation

extension Color {
    /// Creates a color from a color set that you indicate by name.
    ///
    /// Without CoreUI, the color set is read from the asset catalog's source: an `.xcassets` directory
    /// among the bundle's resources (the main bundle's when none is given), or one listed in
    /// `OPENSWIFTUI_ASSET_CATALOGS` (paths separated by `:`). Its dark appearance is used when the
    /// environment's color scheme is dark.
    public init(_ name: String, bundle: Bundle? = nil) {
        self.init(provider: AssetCatalogColor(name: name, bundle: bundle))
    }

    /// A way to specify where to load "main bundle" colors from.
    public static let _mainNamedBundle: Bundle? = nil
}

private struct AssetCatalogColor: ColorProvider {
    var name: String
    var bundle: Bundle?

    func resolve(in environment: EnvironmentValues) -> Color.Resolved {
        guard let set = AssetCatalogs.colorSet(named: name, bundle: bundle) else {
            Log.externalWarning("No color named '\(name)' found in asset catalog for \(bundle?.bundlePath ?? "main bundle (\(Bundle.main.bundlePath))")")
            return .clear
        }
        let dark = environment.colorScheme == .dark
        let entry = set.entry(dark: dark)
        return entry.flatMap { $0.resolved(in: environment) } ?? .clear
    }
}

/// One entry of a color set's `colors`: its appearance and its color, or a system color it refers to.
struct AssetColorEntry {
    var idiom: String
    var dark: Bool
    /// For the light appearance by name, not the one without an appearance.
    var light = false
    var other: Bool
    var colorSpace: String
    var components: [String: Double]
    var reference: String?

    /// A component as the format allows it: a fraction ("0.500"), hex ("0xFF") or 0–255 ("255").
    static func component(_ value: Any?) -> Double? {
        if let n = value as? Double { return n }
        if let n = value as? Int { return Double(n) }
        guard let s = (value as? String)?.trimmingCharacters(in: .whitespaces) else { return nil }
        if s.lowercased().hasPrefix("0x") { return UInt8(s.dropFirst(2), radix: 16).map { Double($0) / 255 } }
        if !s.contains("."), let i = Int(s) { return i <= 1 && s.count == 1 ? Double(i) : Double(i) / 255 }
        return Double(s)
    }

    func resolved(in environment: EnvironmentValues) -> Color.Resolved? {
        if let reference {
            if let type = AssetCatalogs.systemColors[reference] {
                return environment.systemColorDefinition.base.value(for: type, environment: environment)
            }
            // The others UIKit names: systemGroupedBackgroundColor, separatorColor, systemGray2Color…
            guard reference.hasSuffix("Color") else { return nil }
            return Color(_headlessSystem: String(reference.dropLast("Color".count)))?.resolve(in: environment)
        }
        let alpha = Float(components["alpha"] ?? 1)
        if let white = components["white"] {
            return Color.Resolved(colorSpace: .sRGB, red: Float(white), green: Float(white), blue: Float(white), opacity: alpha)
        }
        guard let r = components["red"], let g = components["green"], let b = components["blue"] else { return nil }
        switch colorSpace {
        case "display-p3":
            return Color.Resolved(colorSpace: .displayP3, red: Float(r), green: Float(g), blue: Float(b), opacity: alpha)
        case "extended-linear-srgb":
            return Color.Resolved(colorSpace: .sRGBLinear, red: Float(r), green: Float(g), blue: Float(b), opacity: alpha)
        default:
            // srgb, extended-srgb, and a set that names none.
            return Color.Resolved(colorSpace: .sRGB, red: Float(r), green: Float(g), blue: Float(b), opacity: alpha)
        }
    }
}

struct AssetColorSet {
    var entries: [AssetColorEntry]

    init?(contentsOf url: URL) {
        guard let data = try? Data(contentsOf: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let colors = json["colors"] as? [[String: Any]] else { return nil }
        entries = colors.compactMap { item in
            guard let color = item["color"] as? [String: Any] else { return nil }
            let appearances = item["appearances"] as? [[String: Any]] ?? []
            let luminosity = appearances.first { $0["appearance"] as? String == "luminosity" }?["value"] as? String
            let contrast = appearances.contains { $0["appearance"] as? String == "contrast" }
            var components: [String: Double] = [:]
            for (k, v) in color["components"] as? [String: Any] ?? [:] { components[k] = AssetColorEntry.component(v) }
            return AssetColorEntry(
                idiom: item["idiom"] as? String ?? "universal",
                dark: luminosity == "dark",
                light: luminosity == "light",
                other: contrast || (luminosity != nil && luminosity != "dark" && luminosity != "light"),
                colorSpace: color["color-space"] as? String ?? "srgb",
                components: components,
                reference: color["reference"] as? String
            )
        }
    }

    /// The entry for the appearance: the dark or the light one when there is one, else the one without an appearance;
    /// a universal entry before a device's.
    func entry(dark: Bool) -> AssetColorEntry? {
        let candidates = entries.filter { !$0.other }
        let rank: (AssetColorEntry) -> Int = { ["universal": 0, "iphone": 1, "ipad": 2][$0.idiom] ?? 3 }
        let pick: ([AssetColorEntry]) -> AssetColorEntry? = { $0.min { rank($0) < rank($1) } }
        if dark, let e = pick(candidates.filter(\.dark)) { return e }
        if !dark, let e = pick(candidates.filter(\.light)) { return e }
        return pick(candidates.filter { !$0.dark && !$0.light }) ?? pick(candidates)
    }
}

enum AssetCatalogs {
    /// System colors a color set may refer to, by the names the format uses.
    static let systemColors: [String: SystemColorType] = [
        "systemRedColor": .red, "systemOrangeColor": .orange, "systemYellowColor": .yellow,
        "systemGreenColor": .green, "systemTealColor": .teal, "systemMintColor": .mint,
        "systemCyanColor": .cyan, "systemBlueColor": .blue, "systemIndigoColor": .indigo,
        "systemPurpleColor": .purple, "systemPinkColor": .pink, "systemBrownColor": .brown,
        "systemGrayColor": .gray, "labelColor": .primary, "secondaryLabelColor": .secondary,
        "tertiaryLabelColor": .tertiary, "quaternaryLabelColor": .quaternary,
    ]

    /// The color set the app's Info.plist names as its accent color (`NSAccentColorName`, which Xcode writes there
    /// from the project's settings), nil when it names none or the set holds no color, as a new project's.
    static let accentColor: Color? = {
        // (Not `object(forInfoDictionaryKey:)`: with an InfoPlist.strings, Foundation off Apple platforms answers
        // from that alone.)
        guard let name = Bundle.main.infoDictionary?["NSAccentColorName"] as? String,
              colorSet(named: name, bundle: nil)?.entry(dark: false) != nil else { return nil }
        return Color(name, bundle: nil)
    }()

    private static let cache = AtomicBox<[String: AssetColorSet?]>(wrappedValue: [:])

    /// The `.xcassets` directories where `bundle`'s colors are: among its resources, and those the
    /// environment names.
    static func catalogs(for bundle: Bundle?) -> [URL] {
        var roots: [URL] = []
        if let path = (bundle ?? Bundle.main).resourcePath { roots.append(URL(fileURLWithPath: path)) }
        var found: [URL] = []
        for root in roots { found += xcassets(under: root, depth: 3) }
        for path in (ProcessInfo.processInfo.environment["OPENSWIFTUI_ASSET_CATALOGS"] ?? "").split(separator: ":") where !path.isEmpty {
            let url = URL(fileURLWithPath: String(path))
            found += url.pathExtension == "xcassets" ? [url] : xcassets(under: url, depth: 3)
        }
        return found
    }

    private static func xcassets(under root: URL, depth: Int) -> [URL] {
        guard depth >= 0, let items = try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey]) else { return [] }
        var out: [URL] = []
        for item in items.sorted(by: { $0.path < $1.path }) where (try? item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
            if item.pathExtension == "xcassets" { out.append(item) } else { out += xcassets(under: item, depth: depth - 1) }
        }
        return out
    }

    /// `<name>.colorset` in a catalog: `Folder/Name` when its folders provide a namespace, else found
    /// in any folder.
    static func colorSet(named name: String, bundle: Bundle?) -> AssetColorSet? {
        let key = "\(bundle?.bundlePath ?? "<main>")|\(name)"
        if let cached = cache.wrappedValue[key] { return cached }
        let result = setDirectory(named: name, kind: "colorset", bundle: bundle) {
            AssetColorSet(contentsOf: $0.appendingPathComponent("Contents.json"))
        }
        cache.access { $0[key] = result }
        return result
    }

    /// The sets of a bundle's catalogs, in the order a walk of them finds them, by directory name
    /// (`Name.colorset`).
    private static let indexes = AtomicBox<[String: [String: [URL]]]>(wrappedValue: [:])

    private static func index(for bundle: Bundle?) -> [String: [URL]] {
        var sets: [String: [URL]] = [:]
        for catalog in catalogs(for: bundle) {
            guard let e = FileManager.default.enumerator(at: catalog, includingPropertiesForKeys: nil) else { continue }
            for case let url as URL in e where url.pathExtension.hasSuffix("set") {
                sets[url.lastPathComponent, default: []].append(url)
            }
        }
        return sets
    }

    /// The first `<name>.<kind>` directory of the bundle's catalogs that `read` accepts: `Folder/Name`
    /// when its folders provide a namespace, else found in any folder. The catalogs are walked once, and
    /// again for a name they did not have then.
    static func setDirectory<T>(named name: String, kind: String, bundle: Bundle?, read: (URL) -> T?) -> T? {
        let parts = name.split(separator: "/").map(String.init)
        func first(in sets: [String: [URL]]) -> T? {
            for url in sets["\(parts.last ?? name).\(kind)"] ?? [] {
                let folders = url.deletingLastPathComponent().pathComponents.suffix(parts.count - 1)
                if parts.count > 1, Array(folders) != Array(parts.dropLast()) { continue }
                if let found = read(url) { return found }
            }
            return nil
        }
        let key = "\(bundle?.bundlePath ?? "<main>")|\(ProcessInfo.processInfo.environment["OPENSWIFTUI_ASSET_CATALOGS"] ?? "")"
        if let known = indexes.wrappedValue[key], let found = first(in: known) { return found }
        let sets = index(for: bundle)
        indexes.access { $0[key] = sets }
        return first(in: sets)
    }
}
#endif
