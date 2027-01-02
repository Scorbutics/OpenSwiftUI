//
//  HeadlessSystemColors.swift
//  OpenSwiftUICore
//
//  Status: OpenSwiftUI addition. UIKit's system colours by UIColor's names for them, from the colours the
//  engine already draws with, for a host whose UIKit has none of its own.

#if !(canImport(Darwin) && OPENSWIFTUI_LINK_COREUI)
public import Foundation

@_spi(Headless)
extension Color {
    /// `UIColor.<name>` (`systemRed`, `label`, `secondarySystemFill`, `systemGroupedBackground`…), resolved
    /// in the view's colour scheme (a background, a step lighter in a dark sheet); nil for a name that is no system colour.
    public init?(_headlessSystem name: String) {
        guard let color = HeadlessSystemColor(name: name) else { return nil }
        self.init(provider: color)
    }

    /// Its components in sRGB, as it resolves with no view around it (in the light scheme).
    public var _headlessComponents: _HeadlessSnapshot.RGBA {
        let color = resolve(in: EnvironmentValues())
        return .init(red: color.red, green: color.green, blue: color.blue, alpha: color.opacity)
    }
}

private enum HeadlessSystemColor: ColorProvider {
    case type(SystemColorType)
    case background(groups: Int, BackgroundContext)
    case separator
    /// The greys nothing in the engine draws with, as UIKit's documentation gives them: light, dark.
    case grey(UInt32, UInt32)

    init?(name: String) {
        // The names an asset catalog refers to them by are UIColor's, with "Color" after.
        if let type = AssetCatalogs.systemColors[name + "Color"] { self = .type(type); return }
        switch name {
        case "placeholderText": self = .type(.tertiary)
        // (A link keeps its blue on iOS 26.)
        case "link": self = _HeadlessLook.isGlass ? .grey(0x007AFF, 0x0984FF) : .type(.blue)
        case "systemFill": self = .type(.primaryFill)
        case "secondarySystemFill": self = .type(.secondaryFill)
        case "tertiarySystemFill": self = .type(.tertiaryFill)
        case "quaternarySystemFill": self = .type(.quaternaryFill)
        case "systemBackground": self = .background(groups: 0, .normal)
        case "secondarySystemBackground": self = .background(groups: 1, .normal)
        case "tertiarySystemBackground": self = .background(groups: 2, .normal)
        case "systemGroupedBackground": self = .background(groups: 0, .grouped)
        case "secondarySystemGroupedBackground": self = .background(groups: 1, .grouped)
        case "tertiarySystemGroupedBackground": self = .background(groups: 2, .grouped)
        case "separator": self = .separator
        case "opaqueSeparator": self = .grey(0xC6C6C8, 0x38383A)
        case "systemGray2": self = .grey(0xAEAEB2, 0x636366)
        case "systemGray3": self = .grey(0xC7C7CC, 0x48484A)
        case "systemGray4": self = .grey(0xD1D1D6, 0x3A3A3C)
        case "systemGray5": self = .grey(0xE5E5EA, 0x2C2C2E)
        case "systemGray6": self = .grey(0xF2F2F7, 0x1C1C1E)
        // As a colour set names it (OnflowStatus's sort button, motu's ios-apps run 52839443848).
        case "darkText": self = .grey(0x000000, 0x000000)
        default: return nil
        }
    }

    func resolve(in environment: EnvironmentValues) -> Color.Resolved {
        let scheme = environment.colorScheme
        switch self {
        case let .type(type):
            return type.resolve(in: environment)
        case let .background(groups, context):
            return Color.systemBackgroundColor(info: BackgroundInfo(layer: environment.backgroundInfo.layer, groupCount: groups), context: context, scheme: scheme)
        case .separator:
            return SeparatorShapeStyle.color(in: environment).resolve(in: environment)
        case let .grey(light, dark):
            let rgb = scheme == .light ? light : dark
            func part(_ shift: UInt32) -> Float { Float((rgb >> shift) & 0xFF) / 255 }
            return Color.Resolved(red: part(16), green: part(8), blue: part(0), opacity: 1)
        }
    }
}
#endif
