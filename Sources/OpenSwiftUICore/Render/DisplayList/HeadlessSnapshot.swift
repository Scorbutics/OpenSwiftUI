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
        /// The outermost blur the item is under.
        public var blur: Blur?
    }

    /// A text or an image drawn in a box of `size` at the origin, taken to the snapshot by `matrix`
    /// (`a, b, c, d, tx, ty`, as a `CGAffineTransform`'s).
    public struct Placement: Codable, Equatable, Sendable {
        public var matrix: [CGFloat]
        public var size: [CGFloat]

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
    package init(_ list: DisplayList, size: CGSize, scale: CGFloat, culled: Bool = false) {
        width = size.width
        height = size.height
        self.scale = scale
        var visitor = HeadlessSnapshotVisitor()
        if culled { visitor.visible = CGRect(origin: .zero, size: size) }
        visitor.append(list: list, transform: .identity, opacity: 1)
        items = visitor.items
    }
}

// MARK: - HeadlessSnapshotVisitor

private struct HeadlessSnapshotVisitor {
    var items: [_HeadlessSnapshot.Item] = []
    /// The clips around what is being visited.
    var clips: [_HeadlessSnapshot.Clip] = []
    var blurs = 0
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
                append(list: list, transform: inner, opacity: opacity)
                visible = saved
                let shadow = _HeadlessSnapshot.Shadow(
                    color: .init(style.color),
                    radius: style.radius,
                    offset: [style.offset.width, style.offset.height]
                )
                let shadows = items[start...].filter { $0.kind != .other && $0.shadow == nil }.map { caster in
                    var cast = caster
                    cast.shadow = shadow
                    let clips = caster.clips ?? []
                    if clips.count > around {
                        cast.shadow?.clips = Array(clips[around...])
                        cast.clips = around == 0 ? nil : Array(clips[..<around])
                    }
                    return cast
                }
                if style.kind.contains(.only) { items.removeSubrange(start...) }
                items.insert(contentsOf: shadows, at: start)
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
            case let .filter(.colorMultiply(color)):
                // What the list draws, each colour multiplied by `color` in linear light.
                let start = items.count
                append(list: list, transform: inner, opacity: opacity)
                for index in items.indices[start...] {
                    items[index].multiply(by: color)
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
                clips.append(.init(path: path.headlessSVG(transform: inner), evenOdd: style.isEOFilled ? true : nil))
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
        switch content.value {
        case let .color(color):
            entry.kind = .fill
            entry.outline = .rect
            entry.color = .init(color)
        case let .shape(path, paint, fillStyle):
            entry.kind = .fill
            var paintVisitor = HeadlessPaintVisitor()
            paint.visit(&paintVisitor)
            entry.color = paintVisitor.color.map(_HeadlessSnapshot.RGBA.init)
            // The path is in the item's coordinates.
            let local = CGAffineTransform(translationX: item.frame.minX, y: item.frame.minY).concatenating(transform)
            entry.gradient = paintVisitor.gradient(bounds: paintVisitor.bounds ?? path.boundingRect, transform: local)
            switch path.storage {
            case let .rect(rect):
                entry.outline = .rect
                entry.frame = Self.frame(of: rect, in: item, transform: transform)
            case let .ellipse(rect):
                entry.outline = .ellipse
                entry.frame = Self.frame(of: rect, in: item, transform: transform)
            case let .roundedRect(rounded) where rounded.style == .circular:
                entry.outline = .roundedRect
                entry.cornerRadius = min(rounded.cornerSize.width, rounded.cornerSize.height)
                entry.frame = Self.frame(of: rounded.rect, in: item, transform: transform)
            default:
                // Paths, and continuous corners: their curve is not a radius the renderer can
                // draw from (ORBPathStorage+ContinuousCorners.swift).
                entry.outline = .path
                entry.path = path.headlessSVG(transform: local)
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
                    backdrop.curve = [v.0, v.1, v.2, v.3].map(CGFloat.init)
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
            #endif
        case let .image(image):
            entry.kind = .image
            #if !OPENSWIFTUI_LINK_COREUI
            if case let .vectorLayer(layer) = image.contents,
               let symbol = layer.contents as? HeadlessSymbolContents {
                entry.kind = .fill
                entry.outline = .path
                entry.symbol = symbol.name
                entry.color = image.maskColor.map(_HeadlessSnapshot.RGBA.init)
                // The symbol's box is the item's frame; its path is already placed in the box. A
                // resizable symbol's glyph is the frame itself (iOS stretches the glyph, not its box).
                let source = image.resizingInfo == nil ? CGRect(origin: .zero, size: symbol.size) : symbol.drawn
                let local = CGAffineTransform(translationX: -source.minX, y: -source.minY)
                    .concatenating(CGAffineTransform(scaleX: source.width > 0 ? item.frame.width / source.width : 1,
                                                     y: source.height > 0 ? item.frame.height / source.height : 1))
                    .concatenating(CGAffineTransform(translationX: item.frame.minX, y: item.frame.minY))
                    .concatenating(transform)
                entry.path = symbol.path.headlessSVG(transform: local)
                entry.evenOdd = symbol.evenOdd ? true : nil
                // Framed by its glyph, inside the box layout gave the image.
                let glyph = symbol.drawn.applying(local)
                entry.frame = [glyph.minX, glyph.minY, glyph.width, glyph.height]
            } else if case let .vectorLayer(layer) = image.contents,
                      let bitmap = layer.contents as? HeadlessBitmapContents {
                entry.image = bitmap.file.path
                entry.placement = .init(of: item.frame, transform: transform, stretched: true)
                entry.color = image.maskColor.map(_HeadlessSnapshot.RGBA.init)
            }
            #endif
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
}

extension _HeadlessSnapshot.RGBA {
    init(_ color: Color.Resolved) {
        self.init(red: color.red, green: color.green, blue: color.blue, alpha: color.opacity)
    }

    /// This colour multiplied by `color`, component by component in linear light.
    func multiplied(by color: Color.Resolved) -> Self {
        var own = Color.Resolved(red: red, green: green, blue: blue, opacity: alpha)
        own.linearRed *= color.linearRed
        own.linearGreen *= color.linearGreen
        own.linearBlue *= color.linearBlue
        own.opacity *= color.opacity
        return Self(own)
    }
}

extension _HeadlessSnapshot.Item {
    /// Multiplies every colour the item draws with by `color` (`colorMultiply(_:)`).
    mutating func multiply(by color: Color.Resolved) {
        self.color = self.color?.multiplied(by: color)
        if var gradient {
            gradient.stops = gradient.stops.map { .init(location: $0.location, color: $0.color.multiplied(by: color)) }
            self.gradient = gradient
        }
        if let glyphs {
            self.glyphs = glyphs.map { run in
                var run = run
                run.color = run.color?.multiplied(by: color)
                return run
            }
        }
        if var shadow {
            shadow.color = shadow.color.multiplied(by: color)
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

private extension Path {
    /// The path as SVG path data, its points taken through `transform`.
    func headlessSVG(transform: CGAffineTransform) -> String {
        func format(_ point: CGPoint) -> String {
            let p = point.applying(transform)
            func number(_ value: CGFloat) -> String {
                let rounded = (value * 1000).rounded() / 1000
                return rounded == rounded.rounded() ? String(Int(rounded)) : String(Double(rounded))
            }
            return "\(number(p.x)) \(number(p.y))"
        }
        var data: [String] = []
        forEach { element in
            switch element {
            case let .move(to: p): data.append("M\(format(p))")
            case let .line(to: p): data.append("L\(format(p))")
            case let .quadCurve(to: p, control: c): data.append("Q\(format(c)) \(format(p))")
            case let .curve(to: p, control1: c1, control2: c2): data.append("C\(format(c1)) \(format(c2)) \(format(p))")
            case .closeSubpath: data.append("Z")
            }
        }
        return data.joined(separator: " ")
    }
}

#if !(canImport(CoreText) && canImport(Darwin))
extension HeadlessSnapshotVisitor {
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
            var color = run.color ?? .init(red: 0, green: 0, blue: 0, alpha: 1)
            color.alpha *= RedactionGlyph.opacity
            bar.color = color
            bar.outline = .path
            bar.path = path.headlessSVG(transform: transform)
            return bar
        }
    }
}

private extension StyledTextContentView {
    /// The words of the text where ``NonDarwinTextLayout`` sets them in `width`, lines aligned as the
    /// text asks.
    func headlessGlyphs(size: CGSize) -> [_HeadlessSnapshot.Glyphs] {
        guard let unscaled = text.storage, unscaled.length > 0 else {
            return []
        }
        let width = size.width
        // At the scale the text was measured at: shrunk when a minimum scale factor let it fit.
        let scale = text.drawingScale(size: size)
        let alignment = text.layoutProperties.multilineTextAlignment
        // The same text set in the same box is set the same way: a frame that redraws text that did
        // not change (every frame of an animation elsewhere) takes it from here.
        let key = HeadlessGlyphCache.Key(string: unscaled.string, size: size, scale: scale, alignment: alignment)
        if let glyphs = HeadlessGlyphCache.shared.glyphs(key, storage: unscaled) {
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
            for fragment in line.fragments {
                let descriptor = fragment.font.descriptor
                let color = (fragment.attributes[.kitForegroundColor] as? NDColor).map {
                    _HeadlessSnapshot.RGBA(red: Float($0.red), green: Float($0.green), blue: Float($0.blue), alpha: Float($0.alpha))
                }
                var x = offset + fragment.x
                for piece in fragment.font.pieces(of: fragment.text) {
                    glyphs.append(.init(
                        x: x + piece.inset,
                        // A run with a baseline offset is set that much above the line's baseline.
                        baseline: top + line.ascent - ((fragment.attributes[.kitBaselineOffset] as? CGFloat) ?? 0),
                        text: piece.text,
                        pointSize: descriptor.pointSize,
                        weight: descriptor.weight,
                        italic: descriptor.italic,
                        color: color,
                        font: piece.file
                    ))
                    x += piece.width
                }
            }
            top += line.height
        }
        HeadlessGlyphCache.shared.store(key, storage: unscaled, glyphs: glyphs)
        return glyphs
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
