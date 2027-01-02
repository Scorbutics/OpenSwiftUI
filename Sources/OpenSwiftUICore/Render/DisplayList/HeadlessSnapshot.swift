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
        /// Any other path: its geometry is in ``Item/path``.
        case path
    }

    /// A shape an item is clipped to, as SVG path data in the snapshot's coordinates.
    public struct Clip: Codable, Equatable, Sendable {
        public var path: String
        public var evenOdd: Bool?
    }

    /// A gradient that fills a shape, its geometry in the snapshot's coordinates.
    public struct Gradient: Codable, Equatable, Sendable {
        public enum Kind: String, Codable, Sendable {
            /// Along the line from `start` to `end`.
            case linear
            /// From `startRadius` to `endRadius` around `center`; an elliptical gradient has a
            /// vertical radius `aspect` times its horizontal one.
            case radial
            /// Around `center`, from `startAngle` to `endAngle` (radians, clockwise from the
            /// positive x axis on screen).
            case angular
        }

        public struct Stop: Codable, Equatable, Sendable {
            public var location: CGFloat
            public var color: RGBA
        }

        public var kind: Kind
        public var stops: [Stop]
        public var start: [CGFloat]?
        public var end: [CGFloat]?
        public var center: [CGFloat]?
        public var startRadius: CGFloat?
        public var endRadius: CGFloat?
        public var aspect: CGFloat?
        public var startAngle: CGFloat?
        public var endAngle: CGFloat?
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
        /// The file these glyphs are drawn from when it is not the system font's: a font asked for by
        /// name, or the font that has the characters the text's own font has not.
        public var font: String?
        /// Set where the glyphs are underlined or struck through: how wide they are, and the lines' colours. The lines
        /// themselves are fills that follow the text.
        public var width: CGFloat? = nil
        public var underline: RGBA? = nil
        public var strikethrough: RGBA? = nil
        /// How much wider than the font's own the glyphs are drawn, from `x` on: a narrow or a wide font's.
        public var stretch: CGFloat? = nil
    }

    /// A drop shadow: its caster's shape, offset, blurred and filled with `color`.
    public struct Shadow: Codable, Equatable, Sendable {
        public var color: RGBA
        /// The blur radius, in points, as the view's `shadow(radius:)` gave it.
        public var radius: CGFloat
        /// `[dx, dy]` in points.
        public var offset: [CGFloat]
        /// The shapes the caster is clipped to: they shape what casts the shadow, and do not cut the
        /// shadow (the item's own ``Item/clips`` do).
        public var clips: [Clip]?
        /// Whether what casts it casts one shadow with the item before: both are in one clip, or one compositing group.
        public var isJoined: Bool? = nil
    }

    /// How a backdrop shows what is under it: blurred by a Gaussian of `blur` points that sees only what
    /// is under the item (mirrored at its edges), its colours `saturation` times as far from their grey.
    public struct Backdrop: Codable, Equatable, Sendable {
        public var blur: CGFloat
        public var saturation: CGFloat
        /// What each brightness becomes before that (0 to 1): a cubic Bézier's four values, evenly apart. As it is without.
        public var curve: [CGFloat]?
    }

    /// A `blur` an item is drawn under: the items with the same one are drawn together, in the clips inside the
    /// blur, then blurred, in the clips around it.
    public struct Blur: Codable, Equatable, Sendable {
        /// Which blur of the drawing it is.
        public var id: Int
        public var radius: CGFloat
        /// How many of the item's clips, the first ones, are around the blur.
        public var around: Int
    }

    /// A `blendMode` items are drawn under: those with the same one are drawn together, in the clips inside it, then
    /// blended with what is under them, in the clips around it.
    public struct Blend: Codable, Equatable, Sendable {
        /// Which blend of the drawing it is, numbered with its blurs: the outer of two has the smaller number.
        public var id: Int
        /// The mode, as Core Graphics numbers it (`CGBlendMode`). 0, the normal one, is a compositing group's: what is
        /// in it blends with the rest of the group only.
        public var mode: Int32
        /// How many of the item's clips, the first ones, are around the blend.
        public var around: Int
    }

    public struct Item: Codable, Equatable, Sendable {
        public enum Kind: String, Codable, Sendable {
            case fill
            case text
            case image
            /// What is drawn under the item so far, seen through it (``Item/backdrop``): a bar's blur.
            case backdrop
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
        /// The geometry of a ``Outline/path`` fill, as SVG path data (`M`, `L`, `Q`, `C`, `Z`) in
        /// the snapshot's coordinates.
        public var path: String?
        /// Whether the path is filled with the even-odd rule rather than the nonzero one.
        public var evenOdd: Bool?
        /// The gradient that fills the shape, in place of ``color``.
        public var gradient: Gradient?
        /// The shapes the item is clipped to, outermost first: it shows only where all of them
        /// cover.
        public var clips: [Clip]?
        /// Set on the shadow a fill casts, drawn before (under) the fill: the item's geometry is the
        /// caster's, its fill only what makes the caster opaque.
        public var shadow: Shadow?
        /// Set on the fill that stands in for a system symbol (``HeadlessSymbols``): the symbol's
        /// name. The fill's frame is the symbol's box, as the system lays it out; its path is an
        /// open-licence drawing, not the symbol's own.
        public var symbol: String?
        /// Set on an image drawn from an asset catalog's image set: its file (PNG or JPEG), drawn
        /// stretched to the item's frame, as the template's colour (``color``) when it is one.
        public var image: String?
        /// Set on a ``Kind/backdrop``.
        public var backdrop: Backdrop?
        /// Set on a text or an image that is turned, scaled (a text) or mirrored: how it is placed, its
        /// ``frame`` being only the rectangle around it.
        public var placement: Placement?
        /// Set on an image under colour filters (`brightness(_:)`, `saturation(_:)`…): what they make of its colours, the
        /// four rows of a 4 × 5 matrix on red, green, blue, alpha and one. Every other item's own colours have it in them.
        public var tone: [Float]?
        /// Set on an image drawn larger or smaller without smoothing (`interpolation(.none)`).
        public var isUnsmoothed: Bool?
        /// Set on what is seen in perspective (`rotation3DEffect`, `projectionEffect`): its ``frame``, ``path``,
        /// ``placement`` and inner clips are where it was before.
        public var projection: Projection?
        /// The outermost blur the item is under.
        public var blur: Blur?
        /// The blends the item is under, outermost first.
        public var blends: [Blend]?
    }

    /// A projection of the snapshot's plane, which an item is drawn through.
    public struct Projection: Codable, Equatable, Sendable {
        /// Its rows, for a point as a row (`x, y, 1`): the first two and the last of what they give.
        public var matrix: [CGFloat]
        /// How many of the item's clips, the first ones, are around the projection.
        public var around: Int

        /// Where it takes a point.
        public func callAsFunction(_ p: CGPoint) -> CGPoint {
            let m = matrix, w = p.x * m[2] + p.y * m[5] + m[8]
            guard w > 0.001 else { return p }
            return CGPoint(x: (p.x * m[0] + p.y * m[3] + m[6]) / w, y: (p.x * m[1] + p.y * m[4] + m[7]) / w)
        }
    }

    /// A text or an image drawn in a box of `size` at the origin, taken to the snapshot by `matrix`
    /// (`a, b, c, d, tx, ty`, as a `CGAffineTransform`'s).
    public struct Placement: Codable, Equatable, Sendable {
        public var matrix: [CGFloat]
        public var size: [CGFloat]

        init(matrix: [CGFloat], size: [CGFloat]) {
            self.matrix = matrix
            self.size = size
        }

        /// The placement of a box at `frame`, or nil when moving it there is all there is to do; an image
        /// is stretched to its frame, so its scale is in the frame already.
        init?(of frame: CGRect, transform t: CGAffineTransform, stretched: Bool) {
            let isUpright = t.b == 0 && t.c == 0
            guard !(isUpright && (stretched ? t.a >= 0 && t.d >= 0 : t.a == 1 && t.d == 1)) else { return nil }
            let m = CGAffineTransform(translationX: frame.minX, y: frame.minY).concatenating(t)
            matrix = [m.a, m.b, m.c, m.d, m.tx, m.ty]
            size = [frame.width, frame.height]
        }
    }

    /// `culled`: what lies wholly outside the view's bounds, or outside a scroll view's, is left out
    /// (``_HeadlessRenderer/cullsToBounds``). Nil: everything the list holds.
    /// `paths` keeps the paths written from one snapshot of a view to its next.
    package init(_ list: DisplayList, size: CGSize, scale: CGFloat, culled: Bool = false, paths: HeadlessPathCache = .init()) {
        width = size.width
        height = size.height
        self.scale = scale
        paths.nextSnapshot()
        var visitor = HeadlessSnapshotVisitor(paths: paths)
        if culled { visitor.visible = CGRect(origin: .zero, size: size) }
        visitor.append(list: list, transform: .identity, opacity: 1)
        items = visitor.items
    }
}

// MARK: - HeadlessSnapshotVisitor

private struct HeadlessSnapshotVisitor {
    let paths: HeadlessPathCache
    var items: [_HeadlessSnapshot.Item] = []
    /// The clips around what is being visited.
    var clips: [_HeadlessSnapshot.Clip] = []
    var blurs = 0
    /// How many shadows are around what is being visited.
    var shadows = 0
    /// When culling, the part of the root that can show (root coordinates): the view's bounds, within
    /// the scroll views around what is being visited, grown by the reach of the shadows around it. What
    /// lies wholly outside is left out. Nil: nothing is culled.
    var visible: CGRect?

    /// Whether a rect (root coordinates) can show.
    private func shows(_ rect: CGRect) -> Bool {
        guard let visible, !rect.isNull, !rect.isInfinite else { return true }
        // Half a point out: a hairline (zero wide or high) intersects nothing, yet draws.
        return rect.insetBy(dx: -0.5, dy: -0.5).intersects(visible)
    }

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
            case let .transform(placement) where placement.affineTransform != nil:
                // `rotationEffect` is a transform of its own, not an affine one.
                append(list: list, transform: placement.affineTransform!.concatenating(inner), opacity: opacity)
            case let .filter(.shadow(style)) where !style.kind.contains(.inner):
                // What the list draws, and under it the shadow of each thing it draws, in the shape
                // it is drawn in: clipped by the clips inside the shadow, not by those around it.
                let start = items.count
                let around = clips.count
                // A caster just outside can blur into view: its reach grows what can show, meanwhile.
                let saved = visible
                if let shown = visible {
                    let reach = 3 * style.radius + max(abs(style.offset.width), abs(style.offset.height))
                    visible = shown.insetBy(dx: -reach, dy: -reach)
                }
                let outside = blurs
                shadows += 1
                append(list: list, transform: inner, opacity: opacity)
                shadows -= 1
                visible = saved
                let shadow = _HeadlessSnapshot.Shadow(
                    color: .init(style.color),
                    radius: style.radius,
                    offset: [style.offset.width, style.offset.height]
                )
                // A material does not show the shadow it is in: that is only around it (Rminsh/Cards' card on iOS, ios-apps
                // run 51817837496: the material's colour over the bare page).
                let glass = items[start...].filter { $0.kind == .backdrop && $0.shadow == nil }.map { item -> _HeadlessSnapshot.Clip in
                    // Its rounded shape, when it is cut to one: a rectangle around that adds nothing.
                    let f = item.frame, inside = (item.clips ?? []).dropFirst(around)
                    let shape = inside.last { $0.path.contains("C") || $0.path.contains("Q") } ?? inside.last ?? .init(path: "M\(f[0]),\(f[1]) L\(f[0] + f[2]),\(f[1]) L\(f[0] + f[2]),\(f[1] + f[3]) L\(f[0]),\(f[1] + f[3]) Z")
                    return .init(path: "M-100000,-100000 L100000,-100000 L100000,100000 L-100000,100000 Z " + shape.path, evenOdd: true)
                }
                func shadowed(_ caster: _HeadlessSnapshot.Item) -> _HeadlessSnapshot.Item {
                    var cast = caster
                    cast.shadow = shadow
                    // A group in the shadow is what casts it, not what it is drawn in.
                    cast.blends = caster.blends?.filter { $0.id <= outside }
                    if cast.blends?.isEmpty == true { cast.blends = nil }
                    let clips = caster.clips ?? []
                    if clips.count > around {
                        cast.shadow?.clips = Array(clips[around...])
                        cast.clips = around == 0 ? nil : Array(clips[..<around])
                    }
                    if !glass.isEmpty { cast.clips = (cast.clips ?? []) + glass }
                    return cast
                }
                // Each thing's shadow falls on what is under it, the rest of the list included (Crypro's round buttons on
                // iOS, ios-apps run 52137570800: the ring and the icon glow over the button's own fill). What a clip or a
                // compositing group holds casts its shadow as one.
                let drawn = Array(items[start...])
                items.removeSubrange(start...)
                var index = 0
                while index < drawn.count {
                    let first = drawn[index], clip = first.clips?.dropFirst(around).first, group = first.blends?.first?.id
                    var end = index + 1
                    if clip != nil || group != nil {
                        while end < drawn.count, drawn[end].clips?.dropFirst(around).first == clip, drawn[end].blends?.first?.id == group { end += 1 }
                    }
                    let casters = drawn[index..<end]
                    // (A mask in it draws nothing: what it covers casts as if whole.)
                    var casts = casters.filter { caster in
                        caster.kind != .other && caster.shadow == nil
                            && !(caster.blends ?? []).contains { $0.id > outside && ($0.mode == 22 || $0.mode == 23) }
                    }.map(shadowed)
                    for index in casts.indices.dropFirst() { casts[index].shadow?.isJoined = true }
                    items += casts
                    if !style.kind.contains(.only) { items += casters }
                    index = end
                }
            case let .filter(.blur(style)) where style.radius > 0:
                let start = items.count
                let around = clips.count
                blurs += 1
                let blur = _HeadlessSnapshot.Blur(id: blurs, radius: style.radius, around: around)
                let saved = visible
                if let shown = visible { visible = shown.insetBy(dx: -3 * style.radius, dy: -3 * style.radius) }
                append(list: list, transform: inner, opacity: opacity)
                visible = saved
                for index in items.indices[start...] { items[index].blur = blur }
            case let .blendMode(.blendMode(mode)) where mode != .normal:
                blend(mode.rawValue) { $0.append(list: list, transform: inner, opacity: opacity) }
            case .compositingGroup:
                // Drawn by itself only where that can show: a blend in it.
                let start = items.count
                let count = blurs
                blend(0) { $0.append(list: list, transform: inner, opacity: opacity) }
                // (In a shadow it says what casts one.)
                if shadows == 0, !items[start...].contains(where: { ($0.blends?.count ?? 0) > 1 }) {
                    for index in items.indices[start...] { items[index].blends = nil }
                    if blurs == count + 1 { blurs = count }
                }
            case let .mask(mask, options):
                // The content by itself, then only as much of it as the mask covers (Core Graphics' "destination in", or
                // "out" for the inverse).
                let start = items.count
                let mode: GraphicsContext.BlendMode = options.contains(.inverse) ? .destinationOut : .destinationIn
                blend(0) {
                    $0.append(list: list, transform: inner, opacity: opacity)
                    guard $0.items.count > start else { return }
                    // The mask is there even where it draws nothing, and wherever the content does: a clear rectangle.
                    let box = $0.items[start...].reduce(CGRect(origin: .zero, size: item.frame.size).applying(inner)) { box, item in
                        let f = item.frame, rect = CGRect(x: f[0], y: f[1], width: f[2], height: f[3])
                        return rect.isNull || rect.isInfinite ? box : box.union(rect)
                    }.insetBy(dx: -100, dy: -100)
                    $0.blend(mode.rawValue) {
                        var cover = _HeadlessSnapshot.Item(
                            kind: .fill,
                            frame: [box.minX, box.minY, box.width, box.height],
                            identity: Int(item.identity.value),
                            opacity: 0
                        )
                        cover.color = .init(Color.Resolved.clear)
                        cover.outline = .rect
                        if !$0.clips.isEmpty { cover.clips = $0.clips }
                        $0.items.append(cover)
                        let first = $0.items.count
                        $0.append(list: mask, transform: inner, opacity: 1)
                        // Nothing is under a mask to be seen through a material: it covers all of its shape (motu's
                        // recording of swiftui-tab-bar, run 52295524309: a picture masked by a bar of a material).
                        for index in $0.items.indices[first...] where $0.items[index].kind == .backdrop {
                            $0.items[index].kind = .fill
                            $0.items[index].backdrop = nil
                            $0.items[index].color = .init(Color.Resolved.black)
                        }
                    }
                }
            case let .filter(.colorMultiply(color)):
                // What the list draws, each colour multiplied by `color` in linear light.
                let start = items.count
                append(list: list, transform: inner, opacity: opacity)
                for index in items.indices[start...] {
                    items[index].multiply(by: color)
                }
            case .filter(.luminanceToAlpha):
                // Black, as opaque as what was drawn is bright.
                let start = items.count
                append(list: list, transform: inner, opacity: opacity)
                for index in items.indices[start...] { items[index].recolor { $0.luminanceAsAlpha } }
            case let .filter(filter) where _ColorMatrix(filter) != nil:
                let start = items.count
                append(list: list, transform: inner, opacity: opacity)
                let tone = _ColorMatrix(filter)!
                for index in items.indices[start...] { items[index].apply(tone) }
            case let .transform(placement) where placement.projectionTransform != nil:
                // Drawn as it is without it, on a plane that is then seen in perspective.
                let start = items.count, around = clips.count
                let saved = visible
                visible = nil
                append(list: list, transform: inner, opacity: opacity)
                visible = saved
                let there = ProjectionTransform(inner)
                let seen = there.inverted().concatenating(placement.projectionTransform!).concatenating(there)
                for index in items.indices[start...] {
                    var whole = seen
                    if let m = items[index].projection?.matrix {
                        whole = ProjectionTransform(m11: m[0], m12: m[1], m13: m[2], m21: m[3], m22: m[4], m23: m[5], m31: m[6], m32: m[7], m33: m[8]).concatenating(seen)
                    }
                    items[index].projection = .init(
                        matrix: [whole.m11, whole.m12, whole.m13, whole.m21, whole.m22, whole.m23, whole.m31, whole.m32, whole.m33],
                        around: around
                    )
                }
            case let .platformGroup(factory):
                // Off UIKit the only platform group is a scroll view's (ScrollView.swift): what it
                // shows is clipped to its bounds, as its UIScrollView clips on iOS.
                let outsets = (factory as? any PlatformGroupClipping)?.clipOutsets ?? .zero
                let bounds = Path(CGRect(
                    x: -outsets.leading, y: -outsets.top,
                    width: item.frame.width + outsets.leading + outsets.trailing,
                    height: item.frame.height + outsets.top + outsets.bottom
                ))
                clips.append(.init(path: bounds.headlessSVG(transform: inner), evenOdd: nil))
                // Culling: only what the scroll view's bounds show can show.
                let saved = visible
                if let shown = visible {
                    visible = shown.intersection(CGRect(origin: .zero, size: item.frame.size).applying(inner))
                }
                append(list: list, transform: inner, opacity: opacity)
                visible = saved
                clips.removeLast()
            case let .clip(path, style, options) where !options.contains(.inverse):
                clips.append(.init(path: paths.svg(of: path, transform: inner), evenOdd: style.isEOFilled ? true : nil))
                append(list: list, transform: inner, opacity: opacity)
                clips.removeLast()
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

    /// What `draw` appends is blended with what is under it as one drawing.
    private mutating func blend(_ mode: Int32, _ draw: (inout Self) -> Void) {
        let start = items.count
        blurs += 1
        let blend = _HeadlessSnapshot.Blend(id: blurs, mode: mode, around: clips.count)
        draw(&self)
        for index in items.indices[start...] { items[index].blends = [blend] + (items[index].blends ?? []) }
    }

    /// Where a shape is: its own rectangle, which need not fill its view (`Path(ellipseIn:)` as a view).
    private static func frame(of rect: CGRect, in item: DisplayList.Item, transform: CGAffineTransform) -> [CGFloat] {
        let bounds = rect.offsetBy(dx: item.frame.minX, dy: item.frame.minY).applying(transform)
        return [bounds.minX, bounds.minY, bounds.width, bounds.height]
    }

    private mutating func append(
        content: DisplayList.Content,
        item: DisplayList.Item,
        transform: CGAffineTransform,
        opacity: Float
    ) {
        let frame = item.frame.applying(transform)
        // Culling: a drawing wholly outside what can show is left out, before its text is laid out.
        // A flattened list is visited item by item instead.
        if visible != nil, !shows(frame) {
            if case .flattened = content.value {} else { return }
        }
        var entry = _HeadlessSnapshot.Item(
            kind: .other,
            frame: [frame.minX, frame.minY, frame.width, frame.height],
            identity: Int(item.identity.value),
            opacity: opacity
        )
        var bars: [_HeadlessSnapshot.Item] = []
        // Turned or slanted (not by a quarter): a rectangle is its four corners then, not the box around them.
        let turned = max(abs(transform.b), abs(transform.c)) > 1e-6 && max(abs(transform.a), abs(transform.d)) > 1e-6
        switch content.value {
        case let .color(color):
            entry.kind = .fill
            entry.color = .init(color)
            if turned {
                entry.outline = .path
                entry.path = paths.svg(
                    of: Path(CGRect(origin: .zero, size: item.frame.size)),
                    transform: CGAffineTransform(translationX: item.frame.minX, y: item.frame.minY).concatenating(transform)
                )
            } else {
                entry.outline = .rect
            }
        case let .shape(path, paint, fillStyle):
            entry.kind = .fill
            var paintVisitor = HeadlessPaintVisitor()
            paint.visit(&paintVisitor)
            entry.color = paintVisitor.color.map(_HeadlessSnapshot.RGBA.init)
            // The path is in the item's coordinates.
            let local = CGAffineTransform(translationX: item.frame.minX, y: item.frame.minY).concatenating(transform)
            entry.gradient = paintVisitor.gradient(bounds: paintVisitor.bounds ?? path.boundingRect, transform: local)
            switch path.storage {
            case let .rect(rect) where !turned:
                entry.outline = .rect
                entry.frame = Self.frame(of: rect, in: item, transform: transform)
            case let .ellipse(rect) where !turned:
                entry.outline = .ellipse
                entry.frame = Self.frame(of: rect, in: item, transform: transform)
            case let .roundedRect(rounded) where rounded.style == .circular && !turned:
                entry.outline = .roundedRect
                entry.cornerRadius = min(rounded.cornerSize.width, rounded.cornerSize.height)
                entry.frame = Self.frame(of: rounded.rect, in: item, transform: transform)
            default:
                // Paths, and continuous corners: their curve is not a radius the renderer can
                // draw from (ORBPathStorage+ContinuousCorners.swift).
                entry.outline = .path
                entry.path = paths.svg(of: path, transform: local)
                entry.evenOdd = fillStyle.isEOFilled ? true : nil
            }
        case let .backdrop(effect):
            var backdrop = _HeadlessSnapshot.Backdrop(blur: 0, saturation: 1)
            for filter in effect.filters {
                switch filter {
                case let .blur(style): backdrop.blur = style.radius
                case let .saturation(amount): backdrop.saturation = CGFloat(amount)
                case let .luminanceCurve(luminance):
                    let v = luminance.curve.values
                    backdrop.curve = [v.0, v.1, v.2, v.3].map { CGFloat($0) }
                default: break
                }
            }
            if backdrop.blur > 0 {
                entry.kind = .backdrop
                entry.backdrop = backdrop
            }
        case let .text(text, _):
            entry.kind = .text
            entry.text = text.text.storage?.string
            entry.placement = .init(of: item.frame, transform: transform, stretched: false)
            #if !(canImport(CoreText) && canImport(Darwin))
            let glyphs = text.headlessGlyphs(size: item.frame.size)
            if glyphs.contains(where: { RedactionGlyph.isRedacted($0.text) }) {
                // Placeholder text: each run of the redaction glyph is a bar, drawn after the text.
                let local = CGAffineTransform(translationX: item.frame.minX, y: item.frame.minY).concatenating(transform)
                bars = redactionBars(glyphs, width: item.frame.width, transform: local, entry: entry)
                entry.glyphs = glyphs.filter { !RedactionGlyph.isRedacted($0.text) }
            } else {
                entry.glyphs = glyphs
            }
            for (image, box) in text.headlessAttachments(size: item.frame.size) {
                var picture = entry
                (picture.text, picture.glyphs, picture.placement) = (nil, nil, nil)
                let frame = box.offsetBy(dx: item.frame.minX, dy: item.frame.minY)
                let placed = frame.applying(transform)
                picture.frame = [placed.minX, placed.minY, placed.width, placed.height]
                draw(image, in: frame, transform: transform, into: &picture)
                bars.append(picture)
            }
            bars += lineBars(entry.glyphs ?? [], transform: CGAffineTransform(translationX: item.frame.minX, y: item.frame.minY).concatenating(transform), entry: entry)
            #endif
        case let .image(image):
            draw(image, in: item.frame, transform: transform, into: &entry)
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
        if !clips.isEmpty { entry.clips = clips }
        items.append(entry)
        items.append(contentsOf: bars.map { bar in
            var bar = bar
            bar.clips = entry.clips
            return bar
        })
    }

    /// An image drawn in `frame`: a symbol is its path, a picture its file.
    private func draw(_ image: GraphicsImage, in frame: CGRect, transform: CGAffineTransform, into entry: inout _HeadlessSnapshot.Item) {
        entry.kind = .image
        #if !OPENSWIFTUI_LINK_COREUI
        if case let .vectorLayer(layer) = image.contents,
           let symbol = layer.contents as? HeadlessSymbolContents {
            entry.kind = .fill
            entry.outline = .path
            entry.symbol = symbol.name
            entry.color = (symbol.color ?? image.maskColor).map(_HeadlessSnapshot.RGBA.init)
            // The symbol's box is the item's frame; its path is already placed in the box. A
            // resizable symbol's glyph is the frame itself (iOS stretches the glyph, not its box).
            let source = image.resizingInfo == nil ? CGRect(origin: .zero, size: symbol.size) : symbol.drawn
            let local = CGAffineTransform(translationX: -source.minX, y: -source.minY)
                .concatenating(CGAffineTransform(scaleX: source.width > 0 ? frame.width / source.width : 1,
                                                 y: source.height > 0 ? frame.height / source.height : 1))
                .concatenating(CGAffineTransform(translationX: frame.minX, y: frame.minY))
                .concatenating(transform)
            entry.path = paths.svg(of: symbol.path, transform: local)
            entry.evenOdd = symbol.evenOdd ? true : nil
            // Framed by its glyph, inside the box layout gave the image.
            let glyph = symbol.drawn.applying(local)
            entry.frame = [glyph.minX, glyph.minY, glyph.width, glyph.height]
        } else if case let .vectorLayer(layer) = image.contents,
                  let bitmap = layer.contents as? HeadlessBitmapContents {
            entry.image = bitmap.file.path
            entry.placement = .init(of: frame, transform: transform, stretched: true)
            entry.color = image.maskColor.map(_HeadlessSnapshot.RGBA.init)
            entry.isUnsmoothed = image.interpolation == .none ? true : nil
        }
        #endif
    }
}

extension _HeadlessSnapshot.RGBA {
    init(_ color: Color.Resolved) {
        self.init(red: color.red, green: color.green, blue: color.blue, alpha: color.opacity)
    }

    /// Black at the opacity its luminance in linear light is.
    var luminanceAsAlpha: Self {
        let own = Color.Resolved(red: red, green: green, blue: blue, opacity: alpha)
        let luminance = 0.2126 * own.linearRed + 0.7152 * own.linearGreen + 0.0722 * own.linearBlue
        return Self(Color.Resolved(linearRed: 0, linearGreen: 0, linearBlue: 0, opacity: luminance * own.opacity))
    }

    /// This colour multiplied by `color`, component by component as they are written, not in linear light (motu's
    /// Sixteenths, run 53249008169: orange by half grey is 128, 75, 0).
    func multiplied(by color: Color.Resolved) -> Self {
        Self(red: red * color.red, green: green * color.green, blue: blue * color.blue, alpha: alpha * color.opacity)
    }
}

extension _HeadlessSnapshot.RGBA {
    /// This colour as a colour filter's matrix makes it.
    func toned(by m: _ColorMatrix) -> Self {
        func row(_ a: Float, _ b: Float, _ c: Float, _ d: Float, _ e: Float) -> Float {
            min(max(a * red + b * green + c * blue + d * alpha + e, 0), 1)
        }
        return Self(
            red: row(m.m11, m.m12, m.m13, m.m14, m.m15), green: row(m.m21, m.m22, m.m23, m.m24, m.m25),
            blue: row(m.m31, m.m32, m.m33, m.m34, m.m35), alpha: row(m.m41, m.m42, m.m43, m.m44, m.m45)
        )
    }
}

extension _HeadlessSnapshot.Item {
    /// Gives every colour the item draws with what a colour filter makes of it; an image's pixels, as it is drawn.
    mutating func apply(_ m: _ColorMatrix) {
        if kind == .image, color == nil {
            tone = toned(by: m)
        }
        color = color?.toned(by: m)
        if var gradient {
            gradient.stops = gradient.stops.map { .init(location: $0.location, color: $0.color.toned(by: m)) }
            self.gradient = gradient
        }
        glyphs = glyphs.map { $0.map { run in
            var run = run
            run.color = run.color?.toned(by: m)
            return run
        } }
        if let cast = shadow { shadow?.color = cast.color.toned(by: m) }
    }

    /// Multiplies every colour the item draws with by `color` (`colorMultiply(_:)`); a picture's pixels, as it is drawn.
    mutating func multiply(by color: Color.Resolved) {
        if kind == .image, self.color == nil {
            var m = _ColorMatrix()
            m.m11 = color.red
            m.m22 = color.green
            m.m33 = color.blue
            m.m44 = color.opacity
            tone = toned(by: m)
        }
        recolor { $0.multiplied(by: color) }
    }

    /// The colour matrix of the item's picture, with `m` after the one it has.
    private func toned(by m: _ColorMatrix) -> [Float] {
        let rows = [m.m11, m.m12, m.m13, m.m14, m.m15, m.m21, m.m22, m.m23, m.m24, m.m25,
                    m.m31, m.m32, m.m33, m.m34, m.m35, m.m41, m.m42, m.m43, m.m44, m.m45]
        guard let inner = tone else { return rows }
        return (0 ..< 20).map { i in
            let row = i / 5 * 5, column = i % 5
            return (0 ..< 4).reduce(column == 4 ? rows[row + 4] : 0) { $0 + rows[row + $1] * inner[$1 * 5 + column] }
        }
    }

    /// Every colour the item draws with, as `change` makes it.
    mutating func recolor(_ change: (_HeadlessSnapshot.RGBA) -> _HeadlessSnapshot.RGBA) {
        self.color = self.color.map(change)
        if var gradient {
            gradient.stops = gradient.stops.map { .init(location: $0.location, color: change($0.color)) }
            self.gradient = gradient
        }
        if let glyphs {
            self.glyphs = glyphs.map { run in
                var run = run
                run.color = run.color.map(change)
                return run
            }
        }
        if var shadow {
            shadow.color = change(shadow.color)
            self.shadow = shadow
        }
    }
}

/// A paint the snapshot can describe: a colour, or a gradient and the rectangle its unit points
/// are in.
private protocol HeadlessAnchoredPaint {
    func visitAnchored(_ visitor: inout HeadlessPaintVisitor)
}

extension AnchoredResolvedPaint: HeadlessAnchoredPaint {
    fileprivate func visitAnchored(_ visitor: inout HeadlessPaintVisitor) {
        visitor.bounds = bounds
        visitor.visitPaint(paint)
    }
}

private extension _HeadlessSnapshot.Gradient {
    /// The colour the gradient has at a point.
    func color(at point: CGPoint) -> _HeadlessSnapshot.RGBA? {
        let t: CGFloat
        if let start, let end {
            let dx = end[0] - start[0], dy = end[1] - start[1], length = dx * dx + dy * dy
            t = length == 0 ? 0 : ((point.x - start[0]) * dx + (point.y - start[1]) * dy) / length
        } else if let center, let startRadius, let endRadius {
            let distance = hypot(point.x - center[0], (point.y - center[1]) / (aspect ?? 1))
            t = endRadius == startRadius ? 0 : (distance - startRadius) / (endRadius - startRadius)
        } else if let center, let startAngle, let endAngle, endAngle != startAngle {
            let turn = CGFloat.pi * 2, angle = (atan2(point.y - center[1], point.x - center[0]) - startAngle).truncatingRemainder(dividingBy: turn)
            t = (angle < 0 ? angle + turn : angle) / (endAngle - startAngle)
        } else {
            return stops.first?.color
        }
        guard let after = stops.firstIndex(where: { $0.location >= t }) else { return stops.last?.color }
        guard after > 0 else { return stops.first?.color }
        let a = stops[after - 1], b = stops[after], f = Float((t - a.location) / max(b.location - a.location, 1e-6))
        func mix(_ from: Float, _ to: Float) -> Float { from + (to - from) * f }
        return .init(red: mix(a.color.red, b.color.red), green: mix(a.color.green, b.color.green), blue: mix(a.color.blue, b.color.blue), alpha: mix(a.color.alpha, b.color.alpha))
    }
}

private struct HeadlessPaintVisitor: ResolvedPaintVisitor {
    var color: Color.Resolved?
    var bounds: CGRect?
    var gradientPaint: (any ResolvedPaint)?

    mutating func visitPaint<P>(_ paint: P) where P: ResolvedPaint {
        if let anchored = paint as? HeadlessAnchoredPaint {
            anchored.visitAnchored(&self)
        } else if let color = paint as? Color.Resolved {
            self.color = color
        } else {
            gradientPaint = paint
        }
    }

    /// The gradient in the snapshot's coordinates: `bounds` is where its unit points are, in the
    /// shape's coordinates, which `transform` takes to the snapshot's.
    /// The bounds are only computed for a gradient: a shape's are slow to find.
    func gradient(bounds shapeBounds: @autoclosure () -> CGRect, transform: CGAffineTransform) -> _HeadlessSnapshot.Gradient? {
        guard let paint = gradientPaint else { return nil }
        let bounds = shapeBounds()
        func point(_ unit: UnitPoint) -> [CGFloat] {
            let p = CGPoint(x: bounds.minX + unit.x * bounds.width, y: bounds.minY + unit.y * bounds.height)
                .applying(transform)
            return [p.x, p.y]
        }
        // Radii scale with the transform's area.
        let scale = abs(transform.a * transform.d - transform.b * transform.c).squareRoot()
        // The snapshot's stops are interpolated in device (sRGB) colour: a gradient interpolated in
        // another space (perceptual, the default, or linear) gets stops between its own, sampled in
        // that space, so the device interpolation between them follows it (the oracle's
        // LabProbes.CanvasGradientProbe: a LinearGradient style matches Oklab within one level).
        func stops(_ gradient: ResolvedGradient) -> [_HeadlessSnapshot.Gradient.Stop] {
            let space = gradient.colorSpace
            guard space != .device, gradient.stops.count >= 2 else {
                return gradient.stops.map { .init(location: $0.location, color: .init($0.color)) }
            }
            let samples = 16
            var result: [_HeadlessSnapshot.Gradient.Stop] = []
            for (a, b) in zip(gradient.stops, gradient.stops.dropFirst()) {
                let from = space.convertIn(a.color)
                let to = space.convertIn(b.color)
                for step in 0 ..< samples {
                    let t = Float(step) / Float(samples)
                    var mixed = from
                    mixed.r += (to.r - from.r) * t
                    mixed.g += (to.g - from.g) * t
                    mixed.b += (to.b - from.b) * t
                    mixed.a += (to.a - from.a) * t
                    let location = a.location + (b.location - a.location) * CGFloat(t)
                    result.append(.init(location: location, color: .init(space.convertOut(mixed))))
                }
            }
            if let last = gradient.stops.last {
                result.append(.init(location: last.location, color: .init(last.color)))
            }
            return result
        }
        switch paint {
        case let linear as LinearGradient._Paint:
            return .init(kind: .linear, stops: stops(linear.gradient), start: point(linear.startPoint), end: point(linear.endPoint))
        case let radial as RadialGradient._Paint:
            return .init(
                kind: .radial, stops: stops(radial.gradient), center: point(radial.center),
                startRadius: radial.startRadius * scale, endRadius: radial.endRadius * scale, aspect: 1
            )
        case let elliptical as EllipticalGradient._Paint:
            // The fractions are of the bounds: 0.5 reaches its edges.
            let width = bounds.width * scale
            return .init(
                kind: .radial, stops: stops(elliptical.gradient), center: point(elliptical.center),
                startRadius: elliptical.startRadiusFraction * width, endRadius: elliptical.endRadiusFraction * width,
                aspect: bounds.width > 0 ? bounds.height / bounds.width : 1
            )
        case let angular as AngularGradient._Paint:
            return .init(
                kind: .angular, stops: stops(angular.gradient), center: point(angular.center),
                startAngle: angular.startAngle.radians, endAngle: angular.endAngle.radians
            )
        default:
            return nil
        }
    }
}

// MARK: - HeadlessPathCache

/// The paths of a view's last snapshot as they were written, for its next: most of what a view shows is where it was,
/// and writing a path's points out is most of a snapshot's work (a dial of 360 needles).
package final class HeadlessPathCache {
    private struct Key: Hashable {
        /// The path's box, which the entry's path keeps alive; a rectangle or an ellipse is written anew.
        var box: ObjectIdentifier
        var transform: [CGFloat]
    }

    private var last: [Key: (path: Path, svg: String)] = [:]
    private var current: [Key: (path: Path, svg: String)] = [:]

    package init() {}

    /// What the snapshot before the last one used and the last did not is let go.
    fileprivate func nextSnapshot() {
        last = current
        current.removeAll(keepingCapacity: true)
    }

    fileprivate func svg(of path: Path, transform t: CGAffineTransform) -> String {
        guard case let .path(box) = path.storage else { return path.headlessSVG(transform: t) }
        let key = Key(box: ObjectIdentifier(box), transform: [t.a, t.b, t.c, t.d, t.tx, t.ty])
        if let kept = current[key] { return kept.svg }
        let entry = last[key] ?? (path, path.headlessSVG(transform: t))
        current[key] = entry
        return entry.svg
    }
}

private extension Path {
    /// The path as SVG path data, its points taken through `transform`.
    func headlessSVG(transform: CGAffineTransform) -> String {
        HeadlessPathData.svg(self, transform: transform)
    }
}

#if !(canImport(CoreText) && canImport(Darwin))
extension HeadlessSnapshotVisitor {
    /// The lines under and through words that have them, where iOS draws them: 1 point thick at 12, an eighth of the
    /// size below the baseline (ember-hackernews, run 51686305829); through, across the middle of the small letters.
    func lineBars(_ glyphs: [_HeadlessSnapshot.Glyphs], transform: CGAffineTransform, entry: _HeadlessSnapshot.Item) -> [_HeadlessSnapshot.Item] {
        func bar(_ run: _HeadlessSnapshot.Glyphs, _ color: _HeadlessSnapshot.RGBA?, at top: CGFloat) -> _HeadlessSnapshot.Item? {
            guard let color, let width = run.width else { return nil }
            func pixel(_ value: CGFloat) -> CGFloat { (value * 3).rounded() / 3 }
            let rect = CGRect(x: run.x, y: pixel(run.baseline + top * run.pointSize), width: width, height: max(1 / 3, pixel(run.pointSize / 12)))
            let frame = rect.applying(transform)
            var bar = _HeadlessSnapshot.Item(
                kind: .fill, frame: [frame.minX, frame.minY, frame.width, frame.height], identity: entry.identity, opacity: entry.opacity
            )
            bar.color = color
            bar.outline = .path
            bar.path = Path(rect).headlessSVG(transform: transform)
            return bar
        }
        return glyphs.flatMap { [bar($0, $0.underline, at: 0.125), bar($0, $0.strikethrough, at: -0.31)].compactMap { $0 } }
    }

    /// The bars text redacted as a placeholder is drawn as: one per run of the redaction glyph, on
    /// its baseline, as wide as the run; a line that is not the paragraph's last is justified to the
    /// text's width, as redacted text is set (ResolvedText.swift).
    func redactionBars(
        _ glyphs: [_HeadlessSnapshot.Glyphs],
        width: CGFloat,
        transform: CGAffineTransform,
        entry: _HeadlessSnapshot.Item
    ) -> [_HeadlessSnapshot.Item] {
        let lastBaseline = glyphs.map(\.baseline).max() ?? 0
        return glyphs.filter { RedactionGlyph.isRedacted($0.text) }.map { run in
            let size = run.pointSize
            var runWidth = CGFloat(run.text.unicodeScalars.count) * RedactionGlyph.advance(pointSize: size)
            if run.baseline < lastBaseline - 0.5 {
                runWidth = max(runWidth, width - run.x)
            }
            let height = RedactionGlyph.barHeight * size
            let rect = CGRect(x: run.x, y: run.baseline - height, width: runWidth, height: height)
            let path = Path(roundedRect: rect, cornerRadius: RedactionGlyph.cornerRadius * size, style: .circular)
            let frame = rect.applying(transform)
            var bar = _HeadlessSnapshot.Item(
                kind: .fill,
                frame: [frame.minX, frame.minY, frame.width, frame.height],
                identity: entry.identity,
                opacity: entry.opacity
            )
            // Its colour is the text's, already as faint as a placeholder's (Text.Style.nsAttributes).
            bar.color = run.color ?? .init(red: 0, green: 0, blue: 0, alpha: RedactionGlyph.opacity)
            bar.outline = .path
            bar.path = path.headlessSVG(transform: transform)
            return bar
        }
    }
}

private extension StyledTextContentView {
    /// Where its lines are, from the left: the text's leading edge is at the right where the layout runs from there,
    /// whatever the words' own direction (motu's recording of ExpandableText, run 52689017566: Latin words, right).
    var drawnAlignment: TextAlignment {
        let alignment = text.layoutProperties.multilineTextAlignment
        guard text.layoutProperties.layoutDirection == .rightToLeft else { return alignment }
        return switch alignment {
        case .leading: .trailing
        case .center: .center
        case .trailing: .leading
        }
    }

    /// The images set in the text, each in its place.
    func headlessAttachments(size: CGSize) -> [(GraphicsImage, CGRect)] {
        guard let unscaled = text.storage, unscaled.string.contains(Character.nsAttachment) else { return [] }
        let scale = text.drawingScale(size: size)
        let layout = NonDarwinTextLayout(
            scale == 1 ? unscaled : unscaled.scaled(by: scale), width: size.width + 0.5,
            lineLimit: text.layoutProperties.lineLimit, height: size.height + 0.5
        )
        var images: [(GraphicsImage, CGRect)] = [], top: CGFloat = 0
        let alignment = drawnAlignment
        for line in layout.lines {
            let slack = max(0, size.width - line.width)
            let offset: CGFloat = switch alignment {
            case .leading: 0
            case .center: slack / 2
            case .trailing: slack
            }
            for fragment in line.fragments {
                guard let attachment = fragment.attachment else { continue }
                let box = attachment.graphicsImage.size
                let baseline = top + line.ascent - ((fragment.attributes[.kitBaselineOffset] as? CGFloat) ?? 0)
                images.append((attachment.graphicsImage, CGRect(x: offset + fragment.x, y: baseline + attachment.descent - box.height, width: box.width, height: box.height)))
            }
            top += line.height
        }
        return images
    }

    /// The words of the text where ``NonDarwinTextLayout`` sets them in `width`, lines aligned as the
    /// text asks.
    func headlessGlyphs(size: CGSize) -> [_HeadlessSnapshot.Glyphs] {
        guard let unscaled = text.storage, unscaled.length > 0 else {
            return []
        }
        let width = size.width
        // At the scale the text was measured at: shrunk when a minimum scale factor let it fit.
        let scale = text.drawingScale(size: size)
        let alignment = drawnAlignment
        // The same text set in the same box is set the same way: a frame that redraws text that did
        // not change (every frame of an animation elsewhere) takes it from here.
        let gradients = headlessGradients(size: size)
        if gradients.isEmpty, let glyphs = HeadlessGlyphCache.shared.glyphs(of: unscaled, size: size, scale: scale, alignment: alignment) {
            return glyphs
        }
        let key = HeadlessGlyphCache.Key(string: unscaled.string, size: size, scale: scale, alignment: alignment)
        if gradients.isEmpty, let glyphs = HeadlessGlyphCache.shared.glyphs(key, storage: unscaled) {
            HeadlessGlyphCache.shared.remember(glyphs, of: unscaled, size: size, scale: scale, alignment: alignment)
            return glyphs
        }
        let storage = scale == 1 ? unscaled : unscaled.scaled(by: scale)
        // Cut as it was measured: to its line limit and to its box's height.
        let layout = NonDarwinTextLayout(
            storage, width: width + 0.5, lineLimit: text.layoutProperties.lineLimit, height: size.height + 0.5
        )
        var glyphs: [_HeadlessSnapshot.Glyphs] = []
        var top: CGFloat = 0
        for line in layout.lines {
            let slack = max(0, width - line.width)
            let offset: CGFloat = switch alignment {
            case .leading: 0
            case .center: slack / 2
            case .trailing: slack
            }
            for fragment in line.fragments where fragment.attachment == nil {
                let descriptor = fragment.font.descriptor
                let color = (fragment.attributes[.kitForegroundColor] as? NDColor).map {
                    _HeadlessSnapshot.RGBA(red: Float($0.red), green: Float($0.green), blue: Float($0.blue), alpha: Float($0.alpha))
                }
                // A gradient's key: its place among the text's own styles.
                let gradient = (fragment.attributes[.kitForegroundColor] as? NDColor).flatMap { key in
                    key.red < 0 ? gradients.first { abs(CGFloat(sRGBFromLinear(Float($0.key) / 1024)) - key.blue) < 0.0005 || abs(CGFloat($0.key) / 1024 - key.blue) < 0.0005 }?.value : nil
                }
                func drawn(_ style: NSAttributedString.Key, _ own: NSAttributedString.Key) -> _HeadlessSnapshot.RGBA? {
                    guard let value = fragment.attributes[style] as? NSNumber, value.intValue != 0 else { return nil }
                    let tint = (fragment.attributes[own] as? NDColor).map {
                        _HeadlessSnapshot.RGBA(red: Float($0.red), green: Float($0.green), blue: Float($0.blue), alpha: Float($0.alpha))
                    }
                    return tint ?? color ?? .init(red: 0, green: 0, blue: 0, alpha: 1)
                }
                let under = drawn(.kitUnderlineStyle, .kitUnderlineColor), through = drawn(.kitStrikethroughStyle, .kitStrikethroughColor)
                var x = offset + fragment.x
                // Each letter takes the gradient's colour at its middle.
                let letters: [(piece: String, x: CGFloat)] = gradient == nil ? [] : fragment.text.indices.map { at in
                    (String(fragment.text[at]), fragment.font.pieces(of: String(fragment.text[..<at])).map(\.width).reduce(0, +))
                }
                for (letter, before) in letters {
                    for piece in fragment.font.pieces(of: letter) {
                        let baseline = top + line.ascent - ((fragment.attributes[.kitBaselineOffset] as? CGFloat) ?? 0)
                        glyphs.append(.init(
                            x: x + before + piece.inset, baseline: baseline, text: piece.text, pointSize: descriptor.pointSize,
                            weight: descriptor.weight, italic: descriptor.italic,
                            color: gradient?.color(at: CGPoint(x: x + before + piece.width / 2, y: baseline - descriptor.pointSize * 0.35)),
                            font: piece.file, width: nil, underline: nil, strikethrough: nil, stretch: piece.stretch == 1 ? nil : piece.stretch
                        ))
                    }
                }
                for piece in gradient == nil ? fragment.font.pieces(of: fragment.text) : [] {
                    glyphs.append(.init(
                        x: x + piece.inset,
                        // A run with a baseline offset is set that much above the line's baseline.
                        baseline: top + line.ascent - ((fragment.attributes[.kitBaselineOffset] as? CGFloat) ?? 0),
                        text: piece.text,
                        pointSize: descriptor.pointSize,
                        weight: descriptor.weight,
                        italic: descriptor.italic,
                        color: color,
                        font: piece.file,
                        width: under == nil && through == nil ? nil : piece.width,
                        underline: under, strikethrough: through,
                        stretch: piece.stretch == 1 ? nil : piece.stretch
                    ))
                    x += piece.width
                }
            }
            top += line.height
        }
        if gradients.isEmpty {
            HeadlessGlyphCache.shared.store(key, storage: unscaled, glyphs: glyphs)
            HeadlessGlyphCache.shared.remember(glyphs, of: unscaled, size: size, scale: scale, alignment: alignment)
        }
        return glyphs
    }

    /// The gradients the text is drawn in, over its box, by their place among its styles.
    fileprivate func headlessGradients(size: CGSize) -> [Int: _HeadlessSnapshot.Gradient] {
        var gradients: [Int: _HeadlessSnapshot.Gradient] = [:]
        for (index, style) in text.styles.enumerated() {
            guard case let .paint(paint) = style.fill else { continue }
            var visitor = HeadlessPaintVisitor()
            paint.visit(&visitor)
            gradients[index] = visitor.gradient(bounds: visitor.bounds ?? CGRect(origin: .zero, size: size), transform: .identity)
        }
        return gradients
    }
}

/// Text already set: its glyphs by its string, box, scale and alignment, and its attributes compared
/// whole (font, colour, tracking…) before they are used again.
private final class HeadlessGlyphCache: @unchecked Sendable {
    static let shared = HeadlessGlyphCache()

    struct Key: Hashable {
        var string: String
        var width: CGFloat
        var height: CGFloat
        var scale: CGFloat
        var alignment: Int

        init(string: String, size: CGSize, scale: CGFloat, alignment: TextAlignment) {
            self.string = string
            width = size.width
            height = size.height
            self.scale = scale
            self.alignment = switch alignment {
            case .leading: 0
            case .center: 1
            case .trailing: 2
            }
        }
    }

    private let lock = NSLock()
    private var entries: [Key: [(storage: NSAttributedString, glyphs: [_HeadlessSnapshot.Glyphs])]] = [:]
    private var count = 0

    /// The last glyphs of each text object: a text that did not change is the same object from frame to
    /// frame (`ResolvedStyledText.storage` is never written again), found without comparing attributes.
    /// The object is kept, so that its identity stays its own.
    private var recent: [ObjectIdentifier: Recent] = [:]

    private struct Recent {
        var storage: NSAttributedString
        var size: CGSize
        var scale: CGFloat
        var alignment: TextAlignment
        var glyphs: [_HeadlessSnapshot.Glyphs]
    }

    func glyphs(
        of storage: NSAttributedString, size: CGSize, scale: CGFloat, alignment: TextAlignment
    ) -> [_HeadlessSnapshot.Glyphs]? {
        lock.lock()
        defer { lock.unlock() }
        guard let last = recent[ObjectIdentifier(storage)],
              last.size == size, last.scale == scale, last.alignment == alignment
        else { return nil }
        return last.glyphs
    }

    func remember(
        _ glyphs: [_HeadlessSnapshot.Glyphs],
        of storage: NSAttributedString, size: CGSize, scale: CGFloat, alignment: TextAlignment
    ) {
        lock.lock()
        defer { lock.unlock() }
        if recent.count >= 2048 { recent = [:] }
        recent[ObjectIdentifier(storage)] = Recent(
            storage: storage, size: size, scale: scale, alignment: alignment, glyphs: glyphs
        )
    }

    func glyphs(_ key: Key, storage: NSAttributedString) -> [_HeadlessSnapshot.Glyphs]? {
        lock.lock()
        defer { lock.unlock() }
        return entries[key]?.first { $0.storage === storage || $0.storage.isEqual(to: storage) }?.glyphs
    }

    func store(_ key: Key, storage: NSAttributedString, glyphs: [_HeadlessSnapshot.Glyphs]) {
        lock.lock()
        defer { lock.unlock() }
        // A bound, not an eviction policy: text that changes every frame (a counter) is set once each.
        if count >= 2048 {
            entries = [:]
            count = 0
        }
        entries[key, default: []].append((storage.copy() as! NSAttributedString, glyphs))
        count += 1
    }
}
#endif
#endif
