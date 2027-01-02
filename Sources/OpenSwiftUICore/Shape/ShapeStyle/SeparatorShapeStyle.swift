//
//  SeparatorShapeStyle.swift
//  OpenSwiftUICore
//
//  Audited for 6.5.4
//  Status: Complete
//  ID: 43B3709EE4A9B8504AC89AFCD0D99421

extension ShapeStyle where Self == SeparatorShapeStyle {
    /// A style appropriate for foreground separator or border lines.
    ///
    /// For information about how to use shape styles, see ``ShapeStyle``.
    @_alwaysEmitIntoClient
    public static var separator: SeparatorShapeStyle { .init() }
}

/// A style appropriate for foreground separator or border lines.
///
/// You can also use ``ShapeStyle/separator`` to construct this style.
public struct SeparatorShapeStyle: ShapeStyle {
    /// Creates a new separator shape style instance.
    public init() {
        _openSwiftUIEmptyStub()
    }

    nonisolated public static func _makeView<S>(
        view: _GraphValue<_ShapeView<S, SeparatorShapeStyle>>,
        inputs: _ViewInputs
    ) -> _ViewOutputs where S: Shape {
        legacyMakeShapeView(view: view, inputs: inputs)
    }
}

extension SeparatorShapeStyle {
    /// The separator's color where there is no material behind it.
    static func color(in environment: EnvironmentValues) -> Color {
        let colorScheme = environment.colorScheme
        let colorSchemeContrast = environment.colorSchemeContrast
        #if !canImport(Darwin)
        // iOS 26's (motu's TwentySix, run 53256070733: 232 over white, 220 over 242; 42 over black, 56 over 28).
        if _HeadlessLook.isGlass, colorSchemeContrast == .standard {
            return colorScheme == .light ? Color(white: 0, opacity: 0.09) : Color(.sRGB, red: 84 / 255, green: 84 / 255, blue: 88 / 255, opacity: 0.5)
        }
        #endif
        return Color(
            .sRGB,
            red: colorScheme != .light ? 84 / 255 : 60 / 255,
            green: colorScheme != .light ? 84 / 255 : 60 / 255,
            blue: colorScheme != .light ? 88 / 255 : 67 / 255,
            opacity: ((colorScheme != .light) ? 0.6 : 0.29) + ((colorSchemeContrast != .standard) ? 0.08 : 0.0)
        )
    }

    public func _apply(to shape: inout _ShapeStyle_Shape) {
        let environment = shape.environment
        #if os(macOS)
        shape.role = .fill
        environment.defaultSeparatorShapeStyle._apply(to: &shape)
        #else
        #if os(visionOS)
        let backgroundMaterial = environment.backgroundMaterial
            ?? (environment.isVisionEnabled && environment.isPlatterPresent ? Material(.vibrantGlassContent) : nil)
        #else
        let backgroundMaterial = environment.backgroundMaterial
        #endif
        if let backgroundMaterial {
            shape.role = .separator
            ForegroundMaterialStyle(material: backgroundMaterial)._apply(to: &shape)
        } else {
            Self.color(in: environment)._apply(to: &shape)
        }
        #endif
    }

    public static func _apply(to type: inout _ShapeStyle_ShapeType) {
        type.result = .bool(true)
    }
}

private struct DefaultSeparatorShapeStyleKey: EnvironmentKey {
    static var defaultValue: HierarchicalShapeStyle { .quaternary }
}

extension EnvironmentValues {
    package var defaultSeparatorShapeStyle: HierarchicalShapeStyle {
        get { self[DefaultSeparatorShapeStyleKey.self] }
        set { self[DefaultSeparatorShapeStyleKey.self] = newValue }
    }
}
