//
//  HeadlessSnapshot.swift
//  OpenSwiftUICore
//
//  Status: OpenSwiftUI addition. What `_HeadlessRenderer` drew, as data.

#if !OPENSWIFTUI_SWIFTUI_RENDERER
public import Foundation
package import OpenCoreGraphicsShims

/// What a view drew: its display list flattened into drawing items, in the view's coordinates
/// (points, origin at its top left), back to front.
@_spi(Headless)
public struct _HeadlessSnapshot: Codable, Equatable, Sendable {
    public var width: CGFloat
    public var height: CGFloat
    public var scale: CGFloat
    public var items: [Item]

    /// A colour in sRGB, components from 0 to 1.
    public struct RGBA: Codable, Equatable, Sendable {
        public var red: Float
        public var green: Float
        public var blue: Float
        public var alpha: Float
    }

    /// The outline of a fill: its frame, with rounded corners or as an ellipse.
    public enum Outline: String, Codable, Equatable, Sendable {
        case rect
        case roundedRect
        case ellipse
        /// Any other path: drawn as its bounding box until paths are rendered.
        case path
    }

    /// A word of text, at `x` from the item's left and on a baseline `baseline` below its top.
    public struct Glyphs: Codable, Equatable, Sendable {
        public var x: CGFloat
        public var baseline: CGFloat
        public var text: String
        public var pointSize: CGFloat
        /// A ``Font/Weight`` value: `0` regular, `0.3` semibold, `0.4` bold.
        public var weight: CGFloat
        public var italic: Bool
        public var color: RGBA?
    }

    public struct Item: Codable, Equatable, Sendable {
        public enum Kind: String, Codable, Sendable {
            case fill
            case text
            case image
            case other
        }

        public var kind: Kind
        /// `[x, y, width, height]` in points.
        public var frame: [CGFloat]
        /// The display list's identity of the item, stable while the view keeps its identity.
        public var identity: Int
        public var opacity: Float
        public var color: RGBA?
        public var outline: Outline?
        public var cornerRadius: CGFloat?
        /// All the text of a text item.
        public var text: String?
        /// A text item's words where they are drawn (platforms without CoreText).
        public var glyphs: [Glyphs]?
    }

    package init(_ list: DisplayList, size: CGSize, scale: CGFloat) {
        width = size.width
        height = size.height
        self.scale = scale
        var visitor = HeadlessSnapshotVisitor()
        visitor.append(list: list, transform: .identity, opacity: 1)
        items = visitor.items
    }
}

// MARK: - HeadlessSnapshotVisitor

private struct HeadlessSnapshotVisitor {
    var items: [_HeadlessSnapshot.Item] = []

    mutating func append(list: DisplayList, transform: CGAffineTransform, opacity: Float) {
        for item in list.items {
            append(item: item, transform: transform, opacity: opacity)
        }
    }

    private mutating func append(item: DisplayList.Item, transform: CGAffineTransform, opacity: Float) {
        switch item.value {
        case let .content(content):
            append(content: content, item: item, transform: transform, opacity: opacity)
        case let .effect(effect, list):
            // A nested list is in its item's coordinates.
            let inner = CGAffineTransform(translationX: item.frame.minX, y: item.frame.minY).concatenating(transform)
            switch effect {
            case let .opacity(alpha):
                append(list: list, transform: inner, opacity: opacity * alpha)
            case let .transform(.affine(affine)):
                append(list: list, transform: affine.concatenating(inner), opacity: opacity)
            default:
                append(list: list, transform: inner, opacity: opacity)
            }
        case let .states(states):
            let inner = CGAffineTransform(translationX: item.frame.minX, y: item.frame.minY).concatenating(transform)
            for (_, list) in states.prefix(1) {
                append(list: list, transform: inner, opacity: opacity)
            }
        case .empty:
            break
        }
    }

    private mutating func append(
        content: DisplayList.Content,
        item: DisplayList.Item,
        transform: CGAffineTransform,
        opacity: Float
    ) {
        let frame = item.frame.applying(transform)
        var entry = _HeadlessSnapshot.Item(
            kind: .other,
            frame: [frame.minX, frame.minY, frame.width, frame.height],
            identity: Int(item.identity.value),
            opacity: opacity
        )
        switch content.value {
        case let .color(color):
            entry.kind = .fill
            entry.outline = .rect
            entry.color = .init(color)
        case let .shape(path, paint, _):
            entry.kind = .fill
            entry.color = paint.headlessColor.map(_HeadlessSnapshot.RGBA.init)
            switch path.storage {
            case .rect:
                entry.outline = .rect
            case .ellipse:
                entry.outline = .ellipse
            case let .roundedRect(rounded):
                entry.outline = .roundedRect
                entry.cornerRadius = min(rounded.cornerSize.width, rounded.cornerSize.height)
                let bounds = rounded.rect.offsetBy(dx: item.frame.minX, dy: item.frame.minY).applying(transform)
                entry.frame = [bounds.minX, bounds.minY, bounds.width, bounds.height]
            default:
                entry.outline = .path
            }
        case let .text(text, _):
            entry.kind = .text
            entry.text = text.text.storage?.string
            #if !canImport(CoreText)
            entry.glyphs = text.headlessGlyphs(width: frame.width)
            #endif
        case .image:
            entry.kind = .image
        case let .flattened(list, offset, _):
            append(
                list: list,
                transform: CGAffineTransform(translationX: item.frame.minX + offset.x, y: item.frame.minY + offset.y)
                    .concatenating(transform),
                opacity: opacity
            )
            return
        default:
            break
        }
        items.append(entry)
    }
}

extension _HeadlessSnapshot.RGBA {
    init(_ color: Color.Resolved) {
        self.init(red: color.red, green: color.green, blue: color.blue, alpha: color.opacity)
    }
}

private struct HeadlessColorPaintVisitor: ResolvedPaintVisitor {
    var color: Color.Resolved?

    mutating func visitPaint<P>(_ paint: P) where P: ResolvedPaint {
        color = paint as? Color.Resolved
    }
}

private extension AnyResolvedPaint {
    var headlessColor: Color.Resolved? {
        var visitor = HeadlessColorPaintVisitor()
        visit(&visitor)
        return visitor.color
    }
}

#if !canImport(CoreText)
private extension StyledTextContentView {
    /// The words of the text where ``NonDarwinTextLayout`` sets them in `width`, lines aligned as the
    /// text asks.
    func headlessGlyphs(width: CGFloat) -> [_HeadlessSnapshot.Glyphs] {
        guard let storage = text.storage, storage.length > 0 else {
            return []
        }
        let layout = NonDarwinTextLayout(storage, width: width + 0.5, lineLimit: nil)
        let alignment = text.layoutProperties.multilineTextAlignment
        var glyphs: [_HeadlessSnapshot.Glyphs] = []
        var top: CGFloat = 0
        for line in layout.lines {
            let slack = max(0, width - line.width)
            let offset: CGFloat = switch alignment {
            case .leading: 0
            case .center: slack / 2
            case .trailing: slack
            }
            for fragment in line.fragments {
                let descriptor = fragment.font.descriptor
                let color = (fragment.attributes[.kitForegroundColor] as? NDColor).map {
                    _HeadlessSnapshot.RGBA(red: Float($0.red), green: Float($0.green), blue: Float($0.blue), alpha: Float($0.alpha))
                }
                glyphs.append(.init(
                    x: offset + fragment.x,
                    baseline: top + line.ascent,
                    text: fragment.text,
                    pointSize: descriptor.pointSize,
                    weight: descriptor.weight,
                    italic: descriptor.italic,
                    color: color
                ))
            }
            top += line.height
        }
        return glyphs
    }
}
#endif
#endif
