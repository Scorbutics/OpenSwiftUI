//
//  FillShapeStyle.swift
//  OpenSwiftUICore
//
//  Written from the public interface and documentation of SwiftUI (MIT).
//  Status: Complete

// MARK: - ShapeStyle + FillShapeStyle

@available(OpenSwiftUI_v5_0, *)
extension ShapeStyle where Self == FillShapeStyle {
    /// An overlay fill style for filling shapes.
    ///
    /// This shape style is appropriate for items situated on top of an existing background color. It
    /// incorporates transparency to allow the background color to show through. Its secondary, tertiary
    /// and lower levels are fainter, for larger shapes.
    @_alwaysEmitIntoClient
    public static var fill: FillShapeStyle {
        .init()
    }
}

// MARK: - FillShapeStyle

/// A shape style that displays one of the overlay fills.
///
/// You don't use this type directly. Instead, use ``ShapeStyle/fill``.
@available(OpenSwiftUI_v5_0, *)
public struct FillShapeStyle: ShapeStyle {
    public init() {}

    nonisolated public static func _makeView<S>(view: _GraphValue<_ShapeView<S, FillShapeStyle>>, inputs: _ViewInputs) -> _ViewOutputs where S: Shape {
        legacyMakeShapeView(view: view, inputs: inputs)
    }

    private func base(level: Int) -> Color {
        switch level {
        case ...0: Color(provider: SystemColorType.primaryFill)
        case 1: Color(provider: SystemColorType.secondaryFill)
        case 2: Color(provider: SystemColorType.tertiaryFill)
        default: Color(provider: SystemColorType.quaternaryFill)
        }
    }

    public func _apply(to shape: inout _ShapeStyle_Shape) {
        switch shape.operation {
        case let .resolveStyle(name, levels):
            guard !levels.isEmpty else { return }
            for level in levels {
                var innerShape = shape
                base(level: level)._apply(to: &innerShape)
                shape.stylePack[name, level] = innerShape.stylePack[name, 0]
            }
            shape.result = .pack(shape.stylePack)
        // The level is in the fill already: as a color of its own it is asked for its first.
        case let .prepareText(level):
            shape.operation = .prepareText(level: 0)
            base(level: level)._apply(to: &shape)
        case let .fallbackColor(level):
            shape.result = .color(base(level: level))
        case .copyStyle, .primaryStyle:
            shape.result = .style(AnyShapeStyle(FillShapeStyle()))
        case .modifyBackground:
            break
        case .multiLevel:
            shape.result = .bool(true)
        }
    }

    public static func _apply(to type: inout _ShapeStyle_ShapeType) {
        type.result = .bool(true)
    }
}
