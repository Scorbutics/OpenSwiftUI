//
//  FontDefinition.swift
//  OpenSwiftUICore
//
//  Audited for 6.5.4
//  Status: Complete
//  ID: C17A136ED11B3E0D21D21D182F3B80B2 (SwiftUICore)

#if (canImport(CoreText) && canImport(Darwin))
public import CoreText
#else
public import CoreFoundation
public import Foundation
#endif

// MARK: - FontDefinition

@_spi(Private)
@available(OpenSwiftUI_v2_0, *)
public protocol FontDefinition {
    @available(OpenSwiftUI_v4_0, *)
    static func resolveTextStyleFont(
        textStyle: Font.TextStyle,
        design: Font.Design?,
        weight: Font.Weight?,
        in context: Font.Context
    ) -> CTFontDescriptor

    @available(OpenSwiftUI_v4_0, *)
    static func resolveTextStyleFontInfo(
        textStyle: Font.TextStyle,
        design: Font.Design?,
        weight: Font.Weight?,
        in context: Font.Context
    ) -> Font.ResolvedTraits

    @available(OpenSwiftUI_v4_0, *)
    static func resolveSystemFont(
        size: CGFloat,
        design: Font.Design?,
        weight: Font.Weight?,
        in context: Font.Context
    ) -> CTFontDescriptor

    @available(OpenSwiftUI_v4_0, *)
    static func resolveCustomFont(
        name: String,
        size: CGFloat,
        textStyle: Font.TextStyle?,
        in context: Font.Context
    ) -> CTFontDescriptor

    @available(OpenSwiftUI_v4_4, *)
    static func resolvePrivateTextStyleFont(
        textStyle: CFString,
        design: CFString?,
        weight: Font.Weight?,
        in context: Font.Context
    ) -> CTFontDescriptor

    @available(OpenSwiftUI_v4_4, *)
    static func resolvePrivateTextStyleFontInfo(
        textStyle: CFString,
        design: CFString?,
        weight: Font.Weight?,
        in context: Font.Context
    ) -> Font.ResolvedTraits

    @available(OpenSwiftUI_v5_0, *)
    static func resolvePrivateSystemDesignFont(
        size: CGFloat,
        design: CFString,
        weight: Font.Weight,
        in context: Font.Context
    ) -> CTFontDescriptor

    @available(OpenSwiftUI_v5_0, *)
    static func resolvePrivateSystemDesignFontInfo(
        size: CGFloat,
        design: CFString,
        weight: Font.Weight,
        in context: Font.Context
    ) -> Font.ResolvedTraits

    @available(OpenSwiftUI_v5_0, *)
    static func resolveFont(_ font: CTFont) -> CTFontDescriptor

    @available(OpenSwiftUI_v5_0, *)
    static func resolveFontInfo(_ font: CTFont) -> Font.ResolvedTraits
}

// MARK: - FontDefinition + Extension

@_spi(Private)
@available(OpenSwiftUI_v4_0, *)
extension FontDefinition {
    public static func resolveTextStyleFont(
        textStyle: Font.TextStyle,
        design: Font.Design?,
        weight: Font.Weight?,
        in context: Font.Context
    ) -> CTFontDescriptor {
        DefaultFontDefinition.resolveTextStyleFont(
            textStyle: textStyle,
            design: design,
            weight: weight,
            in: context
        )
    }

    public static func resolveTextStyleFontInfo(
        textStyle: Font.TextStyle,
        design: Font.Design?,
        weight: Font.Weight?,
        in context: Font.Context
    ) -> Font.ResolvedTraits {
        Font.ResolvedTraits(
            textStyle: textStyle,
            weight: weight,
            dynamicTypeSize: .init(context.sizeCategory)
        )
    }

    public static func resolveSystemFont(
        size: CGFloat,
        design: Font.Design?,
        weight: Font.Weight?,
        in context: Font.Context
    ) -> CTFontDescriptor {
        DefaultFontDefinition.resolveSystemFont(
            size: size,
            design: design,
            weight: weight,
            in: context
        )
    }

    public static func resolveCustomFont(
        name: String,
        size: CGFloat,
        textStyle: Font.TextStyle?,
        in context: Font.Context
    ) -> CTFontDescriptor {
        #if (canImport(CoreText) && canImport(Darwin))
        let newSize: CGFloat
        if _SemanticFeature_v2.isEnabled, let textStyle {
            newSize = round(Font.scaleFactor(textStyle: textStyle, in: .init(context.sizeCategory)) * size)
        } else {
            newSize = size
        }
        return CTFontDescriptorCreateWithNameAndSize(name as CFString, newSize)
        #else
        // A font the app brings (PlatformFontFace.appFonts) is found by its name; a name there is no
        // font for falls back to the system font at the size asked, as iOS draws it. Both are scaled
        // with their text style.
        let newSize: CGFloat
        if _SemanticFeature_v2.isEnabled, let textStyle {
            newSize = round(Font.scaleFactor(textStyle: textStyle, in: .init(context.sizeCategory)) * size)
        } else {
            newSize = size
        }
        if PlatformFontFace.appFont(named: name, weight: 0) != nil {
            return CTFontDescriptor(pointSize: newSize, familyName: name)
        }
        if let own = NamedSystemFont(name) {
            return CTFontDescriptor(pointSize: newSize, weight: own.weight, design: own.design, italic: own.isItalic, familyName: own.family)
        }
        return DefaultFontDefinition.resolveSystemFont(size: newSize, design: nil, weight: nil, in: context)
        #endif
    }
}

@_spi(Private)
@available(OpenSwiftUI_v4_0, *)
extension FontDefinition {
    public static func resolvePrivateTextStyleFont(
        textStyle: CFString,
        design: CFString?,
        weight: Font.Weight?,
        in context: Font.Context
    ) -> CTFontDescriptor {
        #if (canImport(CoreText) && canImport(Darwin))
        CTFontDescriptor.fontDescriptor(
            textStyle: textStyle,
            design: design,
            weight: weight,
            sizeCategory: context.sizeCategory,
            legibilityWeight: context.legibilityWeight
        )
        #else
        _openSwiftUIPlatformUnimplementedFailure()
        #endif
    }

    @_spi(Private)
    @available(OpenSwiftUI_v4_0, *)
    public static func resolvePrivateTextStyleFontInfo(
        textStyle: CFString,
        design: CFString?,
        weight: Font.Weight?,
        in context: Font.Context
    ) -> Font.ResolvedTraits {
        #if (canImport(CoreText) && canImport(Darwin))
        Font.ResolvedTraits(
            textStyle: .init(value: textStyle),
            weight: weight,
            dynamicTypeSize: .init(context.sizeCategory)
        )
        #else
        _openSwiftUIPlatformUnimplementedFailure()
        #endif
    }

    @_spi(Private)
    @available(OpenSwiftUI_v5_0, *)
    public static func resolvePrivateSystemDesignFont(
        size: CGFloat,
        design: CFString,
        weight: Font.Weight,
        in context: Font.Context
    ) -> CTFontDescriptor {
        #if (canImport(CoreText) && canImport(Darwin))
        CTFontDescriptor.fontDescriptor(
            size: size,
            design: design,
            weight: weight,
            legibilityWeight: context.legibilityWeight
        )
        #else
        _openSwiftUIPlatformUnimplementedFailure()
        #endif
    }

    @_spi(Private)
    @available(OpenSwiftUI_v5_0, *)
    public static func resolvePrivateSystemDesignFontInfo(
        size: CGFloat,
        design: CFString,
        weight: Font.Weight,
        in context: Font.Context
    ) -> Font.ResolvedTraits {
        Font.ResolvedTraits(
            pointSize: size,
            weight: weight.value
        )
    }

    @_spi(Private)
    @available(OpenSwiftUI_v5_0, *)
    public static func resolveFont(_ font: CTFont) -> CTFontDescriptor {
        #if (canImport(CoreText) && canImport(Darwin))
        CTFontCopyFontDescriptor(font)
        #else
        _openSwiftUIPlatformUnimplementedFailure()
        #endif
    }

    @_spi(Private)
    @available(OpenSwiftUI_v5_0, *)
    public static func resolveFontInfo(_ font: CTFont) -> Font.ResolvedTraits {
        #if (canImport(CoreText) && canImport(Darwin))
        Font.ResolvedTraits(
            pointSize: font.pointSize,
            weight: font.weight
        )
        #else
        _openSwiftUIPlatformUnimplementedFailure()
        #endif
    }
}

// MARK: - DefaultFontDefinition

@_spi(Private)
@available(OpenSwiftUI_v2_0, *)
public enum DefaultFontDefinition: FontDefinition {
    @_spi(Private)
    @available(OpenSwiftUI_v4_0, *)
    public static func resolveTextStyleFont(
        textStyle: Font.TextStyle,
        design: Font.Design?,
        weight: Font.Weight?,
        in context: Font.Context
    ) -> CTFontDescriptor {
        #if (canImport(CoreText) && canImport(Darwin))
        CTFontDescriptor.fontDescriptor(
            textStyle: textStyle.ctTextStyle,
            design: design?.ctFontDesign,
            weight: weight,
            sizeCategory: context.sizeCategory,
            legibilityWeight: context.legibilityWeight
        )
        #else
        let metrics = textStyle.nonDarwinMetrics(.init(context.sizeCategory))
        return CTFontDescriptor(
            pointSize: metrics.pointSize,
            weight: weight?.value ?? metrics.weight,
            design: design,
            emphasizedWeight: weight == nil ? textStyle.emphasizedWeight : nil,
            styleLeading: SystemFontMetrics.current?.leading(of: textStyle, .init(context.sizeCategory)) ?? 0
        )
        #endif
    }

    @_spi(Private)
    @available(OpenSwiftUI_v4_0, *)
    public static func resolveSystemFont(
        size: CGFloat,
        design: Font.Design?,
        weight: Font.Weight?,
        in context: Font.Context
    ) -> CTFontDescriptor {
        #if (canImport(CoreText) && canImport(Darwin))
        CTFontDescriptor.fontDescriptor(
            size: size,
            design: design?.ctFontDesign ?? kCTFontUIFontDesignDefault,
            weight: weight,
            legibilityWeight: context.legibilityWeight
        )
        #else
        CTFontDescriptor(pointSize: size, weight: weight?.value ?? 0, design: design)
        #endif
    }
}

@_spi(Private)
@available(*, unavailable)
extension DefaultFontDefinition: Sendable {}

// MARK: FontDefinitionType

private struct FontDefinitionKey: EnvironmentKey {
    static let defaultValue: FontDefinitionType  = .init(base: DefaultFontDefinition.self)
}

@_spi(Private)
@available(OpenSwiftUI_v2_0, *)
extension EnvironmentValues {
    public var fontDefinition: FontDefinitionType {
        get { self[FontDefinitionKey.self] }
        set { self[FontDefinitionKey.self] = newValue }
    }
}

@_spi(Private)
@available(OpenSwiftUI_v2_0, *)
public struct FontDefinitionType: Hashable {
    var base: any FontDefinition.Type

    public static func == (lhs: FontDefinitionType, rhs: FontDefinitionType) -> Bool {
        lhs.base == rhs.base
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(ObjectIdentifier(base))
    }
}
