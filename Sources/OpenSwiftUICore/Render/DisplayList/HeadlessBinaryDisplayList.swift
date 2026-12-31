//
//  HeadlessBinaryDisplayList.swift
//  OpenSwiftUICore
//
//  Status: OpenSwiftUI addition. `_HeadlessSnapshot` as one flat little-endian buffer per frame, for
//  a host that reads it without parsing JSON (a browser's typed arrays). The layout is in
//  Docs/BinaryDisplayList.md.

#if !OPENSWIFTUI_SWIFTUI_RENDERER
public import Foundation

// MARK: - _HeadlessSnapshot + binary

extension _HeadlessSnapshot {
    /// The first four bytes of a binary snapshot: "OSDL".
    package static let binaryMagic: [UInt8] = [0x4F, 0x53, 0x44, 0x4C]
    /// The version of the layout ``binaryEncoded()`` writes.
    package static let binaryVersion: UInt16 = 4

    /// The snapshot as one contiguous buffer: a header, then tables of fixed-size records (numbers,
    /// items, glyph runs, gradients, gradient stops, shadows, clips) and the strings they name.
    /// Every section starts on 8 bytes. ``init(binary:)`` reads it back to an equal snapshot.
    ///
    ///     let bytes = renderer.render().binaryEncoded()
    ///     let same = try _HeadlessSnapshot(binary: bytes)
    public func binaryEncoded() -> [UInt8] {
        var encoder = HeadlessBinaryEncoder()
        return encoder.encode(self)
    }

    /// A snapshot read from ``binaryEncoded()``'s buffer.
    public init<Bytes: Collection>(binary bytes: Bytes) throws where Bytes.Element == UInt8 {
        let array = Array(bytes)
        self = try array.withUnsafeBytes { buffer in
            var decoder = HeadlessBinaryDecoder(buffer)
            return try decoder.decode()
        }
    }
}

extension _HeadlessSnapshot {
    package init(width: CGFloat, height: CGFloat, scale: CGFloat, items: [Item]) {
        self.width = width
        self.height = height
        self.scale = scale
        self.items = items
    }
}

/// Why a buffer is not a binary snapshot.
@_spi(Headless)
public enum _HeadlessBinaryDisplayListError: Error, Equatable {
    case notADisplayList
    case unsupportedVersion(UInt16)
    case truncated
    case invalidValue(String)
}

// MARK: - Layout

/// The sizes and flags of Docs/BinaryDisplayList.md.
enum HeadlessBinaryLayout {
    static let headerSize = 72
    static let itemSize = 96
    static let glyphSize = 64
    static let gradientSize = 80
    static let stopSize = 24
    static let shadowSize = 40
    static let clipSize = 8
    static let none = UInt32.max

    enum ItemFlag {
        static let color: UInt16 = 1 << 0
        static let cornerRadius: UInt16 = 1 << 1
        static let text: UInt16 = 1 << 2
        static let glyphs: UInt16 = 1 << 3
        static let path: UInt16 = 1 << 4
        static let hasEvenOdd: UInt16 = 1 << 5
        static let evenOdd: UInt16 = 1 << 6
        static let gradient: UInt16 = 1 << 7
        static let clips: UInt16 = 1 << 8
        static let shadow: UInt16 = 1 << 9
        static let symbol: UInt16 = 1 << 10
        static let image: UInt16 = 1 << 11
        static let outline: UInt16 = 1 << 12
    }

    enum GradientFlag {
        static let start: UInt16 = 1 << 0
        static let end: UInt16 = 1 << 1
        static let center: UInt16 = 1 << 2
        static let startRadius: UInt16 = 1 << 3
        static let endRadius: UInt16 = 1 << 4
        static let aspect: UInt16 = 1 << 5
        static let startAngle: UInt16 = 1 << 6
        static let endAngle: UInt16 = 1 << 7
    }

    static let kinds: [_HeadlessSnapshot.Item.Kind] = [.fill, .text, .image, .other, .backdrop]
    static let outlines: [_HeadlessSnapshot.Outline] = [.rect, .roundedRect, .ellipse, .path]
    static let gradientKinds: [_HeadlessSnapshot.Gradient.Kind] = [.linear, .radial, .angular]
}

/// What an item has beyond its record, in one number list: each part is its tag, how many numbers it has, and those.
/// A reader leaves out a part whose tag it does not know.
private enum HeadlessBinaryPart: Int {
    /// The matrix's six numbers, the box's two.
    case placement = 1
    /// The blur, the saturation, then the curve's four when it has one.
    case backdrop = 2
    /// The matrix's twenty.
    case tone = 3
    /// 1 or 0.
    case isUnsmoothed = 4
    /// The clips around it, then the matrix's nine.
    case projection = 5
    /// Its id, its radius, the clips around it.
    case blur = 6
    /// Three for each, the outermost first: its id, its mode, the clips around it.
    case blends = 7
    /// Of one glyph run: its index, its width (or -1), then for the underline and the line through it 1 and a colour, or 0.
    case line = 8
    /// 1: its shadow is cast with the item's before.
    case joined = 9
}

// MARK: - Writer

/// Little-endian bytes, appended.
private struct ByteWriter {
    var bytes: [UInt8] = []

    mutating func u8(_ value: UInt8) { bytes.append(value) }

    mutating func u16(_ value: UInt16) {
        withUnsafeBytes(of: value.littleEndian) { bytes.append(contentsOf: $0) }
    }

    mutating func u32(_ value: UInt32) {
        withUnsafeBytes(of: value.littleEndian) { bytes.append(contentsOf: $0) }
    }

    mutating func i64(_ value: Int64) {
        withUnsafeBytes(of: value.littleEndian) { bytes.append(contentsOf: $0) }
    }

    mutating func f32(_ value: Float) { u32(value.bitPattern) }

    mutating func f64(_ value: Double) {
        withUnsafeBytes(of: value.bitPattern.littleEndian) { bytes.append(contentsOf: $0) }
    }

    mutating func rgba(_ color: _HeadlessSnapshot.RGBA?) {
        let color = color ?? .init(red: 0, green: 0, blue: 0, alpha: 0)
        f32(color.red)
        f32(color.green)
        f32(color.blue)
        f32(color.alpha)
    }

    mutating func zeros(_ count: Int) {
        bytes.append(contentsOf: repeatElement(0, count: count))
    }

    mutating func align(to alignment: Int) {
        zeros((alignment - bytes.count % alignment) % alignment)
    }
}

private struct HeadlessBinaryEncoder {
    typealias Layout = HeadlessBinaryLayout
    typealias Flag = HeadlessBinaryLayout.ItemFlag

    var numbers: [Double] = []
    var items = ByteWriter()
    var glyphs = ByteWriter()
    var glyphCount = 0
    var gradients = ByteWriter()
    var gradientCount = 0
    var stops = ByteWriter()
    var stopCount = 0
    var shadows = ByteWriter()
    var shadowCount = 0
    var clips = ByteWriter()
    var clipCount = 0
    var strings: [String] = []
    var stringIndices: [String: UInt32] = [:]

    mutating func string(_ value: String) -> UInt32 {
        if let index = stringIndices[value] { return index }
        let index = UInt32(strings.count)
        strings.append(value)
        stringIndices[value] = index
        return index
    }

    /// An array of numbers, as its first index in the number table and its count.
    mutating func numbers(_ values: [CGFloat], into writer: inout ByteWriter) {
        writer.u32(UInt32(numbers.count))
        writer.u32(UInt32(values.count))
        numbers.append(contentsOf: values.map { Double($0) })
    }

    mutating func encode(_ snapshot: _HeadlessSnapshot) -> [UInt8] {
        for item in snapshot.items {
            append(item)
        }
        var stringOffsets = ByteWriter()
        var stringBytes: [UInt8] = []
        for value in strings {
            stringOffsets.u32(UInt32(stringBytes.count))
            stringBytes.append(contentsOf: value.utf8)
        }
        stringOffsets.u32(UInt32(stringBytes.count))

        var numberTable = ByteWriter()
        for value in numbers { numberTable.f64(value) }

        let sections = [numberTable.bytes, items.bytes, glyphs.bytes, gradients.bytes, stops.bytes,
                        shadows.bytes, clips.bytes, stringOffsets.bytes, stringBytes]
        let total = Layout.headerSize + sections.reduce(0) { $0 + $1.count }

        var out = ByteWriter()
        out.bytes.reserveCapacity(total)
        out.bytes.append(contentsOf: _HeadlessSnapshot.binaryMagic)
        out.u16(_HeadlessSnapshot.binaryVersion)
        out.u16(UInt16(Layout.headerSize))
        out.f64(Double(snapshot.width))
        out.f64(Double(snapshot.height))
        out.f64(Double(snapshot.scale))
        for count in [snapshot.items.count, glyphCount, gradientCount, stopCount, clipCount, shadowCount,
                      numbers.count, strings.count, stringBytes.count] {
            out.u32(UInt32(count))
        }
        out.u32(UInt32(total))
        for section in sections {
            out.bytes.append(contentsOf: section)
        }
        return out.bytes
    }

    private mutating func append(_ item: _HeadlessSnapshot.Item) {
        var flags: UInt16 = 0
        if item.color != nil { flags |= Flag.color }
        if item.cornerRadius != nil { flags |= Flag.cornerRadius }
        if item.text != nil { flags |= Flag.text }
        if item.glyphs != nil { flags |= Flag.glyphs }
        if item.path != nil { flags |= Flag.path }
        if let evenOdd = item.evenOdd { flags |= Flag.hasEvenOdd | (evenOdd ? Flag.evenOdd : 0) }
        if item.gradient != nil { flags |= Flag.gradient }
        if item.clips != nil { flags |= Flag.clips }
        if item.shadow != nil { flags |= Flag.shadow }
        if item.symbol != nil { flags |= Flag.symbol }
        if item.image != nil { flags |= Flag.image }
        if item.outline != nil { flags |= Flag.outline }

        var record = ByteWriter()
        record.u8(UInt8(Layout.kinds.firstIndex(of: item.kind)!))
        record.u8(item.outline.map { UInt8(Layout.outlines.firstIndex(of: $0)!) } ?? 0)
        record.u16(flags)
        record.f32(item.opacity)
        record.i64(Int64(item.identity))
        record.rgba(item.color)
        record.f64(Double(item.cornerRadius ?? 0))
        numbers(item.frame, into: &record)
        record.u32(item.text.map { string($0) } ?? Layout.none)
        record.u32(item.path.map { string($0) } ?? Layout.none)
        record.u32(item.symbol.map { string($0) } ?? Layout.none)
        record.u32(item.image.map { string($0) } ?? Layout.none)
        // Glyph runs.
        record.u32(UInt32(glyphCount))
        record.u32(UInt32(item.glyphs?.count ?? 0))
        for run in item.glyphs ?? [] {
            append(run)
        }
        // Clips.
        record.u32(UInt32(clipCount))
        record.u32(UInt32(item.clips?.count ?? 0))
        for clip in item.clips ?? [] {
            append(clip)
        }
        // Gradient and shadow.
        if let gradient = item.gradient {
            record.u32(UInt32(gradientCount))
            append(gradient)
        } else {
            record.u32(Layout.none)
        }
        if let shadow = item.shadow {
            record.u32(UInt32(shadowCount))
            shadows.rgba(shadow.color)
            shadows.f64(Double(shadow.radius))
            var offset = ByteWriter()
            numbers(shadow.offset, into: &offset)
            shadows.bytes.append(contentsOf: offset.bytes)
            // The caster's own clips: after the item's, in the same section.
            shadows.u32(shadow.clips == nil ? Layout.none : UInt32(clipCount))
            shadows.u32(UInt32(shadow.clips?.count ?? 0))
            for clip in shadow.clips ?? [] {
                append(clip)
            }
            shadowCount += 1
        } else {
            record.u32(Layout.none)
        }
        numbers(parts(of: item), into: &record)
        assert(record.bytes.count == Layout.itemSize)
        items.bytes.append(contentsOf: record.bytes)
    }

    private func parts(of item: _HeadlessSnapshot.Item) -> [CGFloat] {
        var out: [CGFloat] = []
        func add(_ part: HeadlessBinaryPart, _ values: [CGFloat]) { out += [CGFloat(part.rawValue), CGFloat(values.count)] + values }
        if let placement = item.placement { add(.placement, placement.matrix + placement.size) }
        if let backdrop = item.backdrop { add(.backdrop, [backdrop.blur, backdrop.saturation] + (backdrop.curve ?? [])) }
        if let tone = item.tone { add(.tone, tone.map { CGFloat($0) }) }
        if let isUnsmoothed = item.isUnsmoothed { add(.isUnsmoothed, [isUnsmoothed ? 1 : 0]) }
        if let projection = item.projection { add(.projection, [CGFloat(projection.around)] + projection.matrix) }
        if let blur = item.blur { add(.blur, [CGFloat(blur.id), blur.radius, CGFloat(blur.around)]) }
        if item.shadow?.isJoined == true { add(.joined, [1]) }
        if let blends = item.blends { add(.blends, blends.flatMap { [CGFloat($0.id), CGFloat($0.mode), CGFloat($0.around)] }) }
        for (index, run) in (item.glyphs ?? []).enumerated() where run.width != nil || run.underline != nil || run.strikethrough != nil {
            func line(_ color: _HeadlessSnapshot.RGBA?) -> [CGFloat] {
                color.map { [1, CGFloat($0.red), CGFloat($0.green), CGFloat($0.blue), CGFloat($0.alpha)] } ?? [0]
            }
            add(.line, [CGFloat(index), run.width ?? -1] + line(run.underline) + line(run.strikethrough))
        }
        return out
    }

    private mutating func append(_ clip: _HeadlessSnapshot.Clip) {
        let path = string(clip.path)
        clips.u32(path)
        clips.u8(clip.evenOdd.map { $0 ? 0b11 : 0b01 } ?? 0)
        clips.zeros(3)
        clipCount += 1
    }

    private mutating func append(_ run: _HeadlessSnapshot.Glyphs) {
        glyphs.f64(Double(run.x))
        glyphs.f64(Double(run.baseline))
        glyphs.f64(Double(run.pointSize))
        glyphs.f64(Double(run.weight))
        glyphs.u32(string(run.text))
        glyphs.u8((run.italic ? 1 : 0) | (run.color != nil ? 2 : 0) | (run.font != nil ? 4 : 0))
        glyphs.zeros(3)
        glyphs.rgba(run.color)
        glyphs.u32(run.font.map { string($0) } ?? Layout.none)
        // How much wider it is drawn; 0 where it is not.
        glyphs.u32(run.stretch.map { Float($0).bitPattern } ?? 0)
        glyphCount += 1
    }

    private mutating func append(_ gradient: _HeadlessSnapshot.Gradient) {
        typealias GFlag = HeadlessBinaryLayout.GradientFlag
        var flags: UInt16 = 0
        if gradient.start != nil { flags |= GFlag.start }
        if gradient.end != nil { flags |= GFlag.end }
        if gradient.center != nil { flags |= GFlag.center }
        if gradient.startRadius != nil { flags |= GFlag.startRadius }
        if gradient.endRadius != nil { flags |= GFlag.endRadius }
        if gradient.aspect != nil { flags |= GFlag.aspect }
        if gradient.startAngle != nil { flags |= GFlag.startAngle }
        if gradient.endAngle != nil { flags |= GFlag.endAngle }
        var record = ByteWriter()
        record.u8(UInt8(Layout.gradientKinds.firstIndex(of: gradient.kind)!))
        record.u8(0)
        record.u16(flags)
        record.u32(UInt32(stopCount))
        record.u32(UInt32(gradient.stops.count))
        record.zeros(4)
        numbers(gradient.start ?? [], into: &record)
        numbers(gradient.end ?? [], into: &record)
        numbers(gradient.center ?? [], into: &record)
        for value in [gradient.startRadius, gradient.endRadius, gradient.aspect, gradient.startAngle, gradient.endAngle] {
            record.f64(Double(value ?? 0))
        }
        assert(record.bytes.count == Layout.gradientSize)
        gradients.bytes.append(contentsOf: record.bytes)
        gradientCount += 1
        for stop in gradient.stops {
            stops.f64(Double(stop.location))
            stops.rgba(stop.color)
            stopCount += 1
        }
    }
}

// MARK: - Reader

private struct HeadlessBinaryDecoder {
    typealias Layout = HeadlessBinaryLayout
    typealias Flag = HeadlessBinaryLayout.ItemFlag
    typealias Error = _HeadlessBinaryDisplayListError

    let buffer: UnsafeRawBufferPointer

    init(_ buffer: UnsafeRawBufferPointer) {
        self.buffer = buffer
    }

    struct Sections {
        var numbers = 0, items = 0, glyphs = 0, gradients = 0, stops = 0, shadows = 0, clips = 0
        var stringOffsets = 0, stringBytes = 0
    }

    var sections = Sections()
    var counts: [Int] = []
    var strings: [String] = []

    func check(_ offset: Int, _ size: Int) throws {
        guard offset >= 0, size >= 0, offset + size <= buffer.count else { throw Error.truncated }
    }

    func u8(_ offset: Int) throws -> UInt8 {
        try check(offset, 1)
        return buffer[offset]
    }

    func u16(_ offset: Int) throws -> UInt16 {
        try check(offset, 2)
        return UInt16(littleEndian: buffer.loadUnaligned(fromByteOffset: offset, as: UInt16.self))
    }

    func u32(_ offset: Int) throws -> UInt32 {
        try check(offset, 4)
        return UInt32(littleEndian: buffer.loadUnaligned(fromByteOffset: offset, as: UInt32.self))
    }

    func i64(_ offset: Int) throws -> Int64 {
        try check(offset, 8)
        return Int64(littleEndian: buffer.loadUnaligned(fromByteOffset: offset, as: Int64.self))
    }

    func f32(_ offset: Int) throws -> Float {
        Float(bitPattern: try u32(offset))
    }

    func f64(_ offset: Int) throws -> Double {
        Double(bitPattern: UInt64(bitPattern: try i64(offset)))
    }

    func cgFloat(_ offset: Int) throws -> CGFloat {
        CGFloat(try f64(offset))
    }

    func rgba(_ offset: Int) throws -> _HeadlessSnapshot.RGBA {
        try .init(red: f32(offset), green: f32(offset + 4), blue: f32(offset + 8), alpha: f32(offset + 12))
    }

    func numbers(_ offset: Int) throws -> [CGFloat] {
        let first = Int(try u32(offset))
        let count = Int(try u32(offset + 4))
        guard first + count <= counts[6] else { throw Error.truncated }
        return try (0..<count).map { try cgFloat(sections.numbers + ($0 + first) * 8) }
    }

    func string(_ index: UInt32) throws -> String {
        guard Int(index) < strings.count else { throw Error.invalidValue("string \(index)") }
        return strings[Int(index)]
    }

    func string(at offset: Int, if present: Bool) throws -> String? {
        present ? try string(try u32(offset)) : nil
    }

    mutating func decode() throws -> _HeadlessSnapshot {
        guard buffer.count >= Layout.headerSize,
              Array(buffer[0..<4]) == _HeadlessSnapshot.binaryMagic else {
            throw Error.notADisplayList
        }
        let version = try u16(4)
        guard version == _HeadlessSnapshot.binaryVersion else { throw Error.unsupportedVersion(version) }
        let headerSize = Int(try u16(6))
        counts = try (0..<9).map { Int(try u32(32 + $0 * 4)) }
        guard Int(try u32(68)) == buffer.count else { throw Error.truncated }
        let (itemCount, glyphCount, gradientCount, stopCount, clipCount, shadowCount, numberCount, stringCount, stringByteCount)
            = (counts[0], counts[1], counts[2], counts[3], counts[4], counts[5], counts[6], counts[7], counts[8])
        var offset = headerSize
        func section(_ size: Int) -> Int {
            defer { offset += size }
            return offset
        }
        sections.numbers = section(numberCount * 8)
        sections.items = section(itemCount * Layout.itemSize)
        sections.glyphs = section(glyphCount * Layout.glyphSize)
        sections.gradients = section(gradientCount * Layout.gradientSize)
        sections.stops = section(stopCount * Layout.stopSize)
        sections.shadows = section(shadowCount * Layout.shadowSize)
        sections.clips = section(clipCount * Layout.clipSize)
        sections.stringOffsets = section((stringCount + 1) * 4)
        sections.stringBytes = section(stringByteCount)
        guard offset == buffer.count else { throw Error.truncated }

        strings = try (0..<stringCount).map { index in
            let start = Int(try u32(sections.stringOffsets + index * 4))
            let end = Int(try u32(sections.stringOffsets + (index + 1) * 4))
            guard start <= end, end <= stringByteCount else { throw Error.truncated }
            let bytes = UnsafeRawBufferPointer(rebasing: buffer[(sections.stringBytes + start)..<(sections.stringBytes + end)])
            return String(decoding: bytes, as: UTF8.self)
        }

        var snapshot = _HeadlessSnapshot(width: try cgFloat(8), height: try cgFloat(16), scale: try cgFloat(24), items: [])
        snapshot.items = try (0..<itemCount).map { try item(at: sections.items + $0 * Layout.itemSize) }
        return snapshot
    }

    func enumValue<T>(_ raw: UInt8, in values: [T], _ name: String) throws -> T {
        guard Int(raw) < values.count else { throw Error.invalidValue("\(name) \(raw)") }
        return values[Int(raw)]
    }

    func item(at offset: Int) throws -> _HeadlessSnapshot.Item {
        let flags = try u16(offset + 2)
        func has(_ flag: UInt16) -> Bool { flags & flag != 0 }
        var item = _HeadlessSnapshot.Item(
            kind: try enumValue(try u8(offset), in: Layout.kinds, "kind"),
            frame: try numbers(offset + 40),
            identity: Int(try i64(offset + 8)),
            opacity: try f32(offset + 4)
        )
        if has(Flag.outline) { item.outline = try enumValue(try u8(offset + 1), in: Layout.outlines, "outline") }
        if has(Flag.color) { item.color = try rgba(offset + 16) }
        if has(Flag.cornerRadius) { item.cornerRadius = try cgFloat(offset + 32) }
        item.text = try string(at: offset + 48, if: has(Flag.text))
        item.path = try string(at: offset + 52, if: has(Flag.path))
        item.symbol = try string(at: offset + 56, if: has(Flag.symbol))
        item.image = try string(at: offset + 60, if: has(Flag.image))
        if has(Flag.hasEvenOdd) { item.evenOdd = has(Flag.evenOdd) }
        if has(Flag.glyphs) {
            let first = Int(try u32(offset + 64)), count = Int(try u32(offset + 68))
            guard first + count <= counts[1] else { throw Error.truncated }
            item.glyphs = try (first..<(first + count)).map { try glyphs(at: sections.glyphs + $0 * Layout.glyphSize) }
        }
        if has(Flag.clips) {
            let first = Int(try u32(offset + 72)), count = Int(try u32(offset + 76))
            guard first + count <= counts[4] else { throw Error.truncated }
            item.clips = try clips(first: first, count: count)
        }
        if has(Flag.gradient) {
            let index = Int(try u32(offset + 80))
            guard index < counts[2] else { throw Error.truncated }
            item.gradient = try gradient(at: sections.gradients + index * Layout.gradientSize)
        }
        if has(Flag.shadow) {
            let index = Int(try u32(offset + 84))
            guard index < counts[5] else { throw Error.truncated }
            let shadow = sections.shadows + index * Layout.shadowSize
            let clipsFirst = try u32(shadow + 32)
            item.shadow = _HeadlessSnapshot.Shadow(
                color: try rgba(shadow),
                radius: try cgFloat(shadow + 16),
                offset: try numbers(shadow + 24),
                clips: clipsFirst == Layout.none ? nil : try clips(first: Int(clipsFirst), count: Int(try u32(shadow + 36)))
            )
        }
        try read(numbers(offset + 88), into: &item)
        return item
    }

    func read(_ parts: [CGFloat], into item: inout _HeadlessSnapshot.Item) throws {
        var rest = parts[...]
        while let tag = rest.popFirst() {
            guard let count = rest.popFirst(), count >= 0, Int(count) <= rest.count else { throw Error.truncated }
            var v = Array(rest.prefix(Int(count)))
            rest.removeFirst(v.count)
            func need(_ count: Int) throws { guard v.count >= count else { throw Error.invalidValue("part \(Int(tag))") } }
            switch HeadlessBinaryPart(rawValue: Int(tag)) {
            case .placement:
                try need(8)
                item.placement = .init(matrix: Array(v[..<6]), size: Array(v[6...]))
            case .backdrop:
                try need(2)
                item.backdrop = .init(blur: v[0], saturation: v[1], curve: v.count > 2 ? Array(v[2...]) : nil)
            case .tone: item.tone = v.map { Float($0) }
            case .isUnsmoothed: item.isUnsmoothed = v.first == 1
            case .projection:
                try need(10)
                item.projection = .init(matrix: Array(v[1...]), around: Int(v[0]))
            case .blur:
                try need(3)
                item.blur = .init(id: Int(v[0]), radius: v[1], around: Int(v[2]))
            case .blends:
                var blends: [_HeadlessSnapshot.Blend] = []
                for i in stride(from: 0, to: v.count - v.count % 3, by: 3) {
                    blends.append(_HeadlessSnapshot.Blend(id: Int(v[i]), mode: Int32(v[i + 1]), around: Int(v[i + 2])))
                }
                item.blends = blends
            case .joined: item.shadow?.isJoined = v.first == 1 ? true : nil
            case .line:
                try need(4)
                let index = Int(v[0])
                guard item.glyphs?.indices.contains(index) == true else { throw Error.invalidValue("run \(index)") }
                if v[1] >= 0 { item.glyphs![index].width = v[1] }
                v.removeFirst(2)
                func line() throws -> _HeadlessSnapshot.RGBA? {
                    guard !v.isEmpty, v.removeFirst() == 1 else { return nil }
                    try need(4)
                    defer { v.removeFirst(4) }
                    return .init(red: Float(v[0]), green: Float(v[1]), blue: Float(v[2]), alpha: Float(v[3]))
                }
                item.glyphs![index].underline = try line()
                item.glyphs![index].strikethrough = try line()
            case nil: break
            }
        }
    }

    func clips(first: Int, count: Int) throws -> [_HeadlessSnapshot.Clip] {
        guard first + count <= counts[4] else { throw Error.truncated }
        return try (first..<(first + count)).map { index in
            let clip = sections.clips + index * Layout.clipSize
            let evenOdd = try u8(clip + 4)
            return _HeadlessSnapshot.Clip(
                path: try string(try u32(clip)),
                evenOdd: evenOdd & 1 != 0 ? evenOdd & 2 != 0 : nil
            )
        }
    }

    func glyphs(at offset: Int) throws -> _HeadlessSnapshot.Glyphs {
        let flags = try u8(offset + 36), stretch = Float(bitPattern: try u32(offset + 60))
        return _HeadlessSnapshot.Glyphs(
            x: try cgFloat(offset),
            baseline: try cgFloat(offset + 8),
            text: try string(try u32(offset + 32)),
            pointSize: try cgFloat(offset + 16),
            weight: try cgFloat(offset + 24),
            italic: flags & 1 != 0,
            color: flags & 2 != 0 ? try rgba(offset + 40) : nil,
            font: flags & 4 != 0 ? try string(try u32(offset + 56)) : nil,
            stretch: stretch > 0 ? CGFloat(stretch) : nil
        )
    }

    func gradient(at offset: Int) throws -> _HeadlessSnapshot.Gradient {
        typealias GFlag = HeadlessBinaryLayout.GradientFlag
        let flags = try u16(offset + 2)
        func has(_ flag: UInt16) -> Bool { flags & flag != 0 }
        let first = Int(try u32(offset + 4)), count = Int(try u32(offset + 8))
        guard first + count <= counts[3] else { throw Error.truncated }
        let stops = try (first..<(first + count)).map { index in
            let stop = sections.stops + index * Layout.stopSize
            return _HeadlessSnapshot.Gradient.Stop(location: try cgFloat(stop), color: try rgba(stop + 8))
        }
        return _HeadlessSnapshot.Gradient(
            kind: try enumValue(try u8(offset), in: Layout.gradientKinds, "gradient kind"),
            stops: stops,
            start: has(GFlag.start) ? try numbers(offset + 16) : nil,
            end: has(GFlag.end) ? try numbers(offset + 24) : nil,
            center: has(GFlag.center) ? try numbers(offset + 32) : nil,
            startRadius: has(GFlag.startRadius) ? try cgFloat(offset + 40) : nil,
            endRadius: has(GFlag.endRadius) ? try cgFloat(offset + 48) : nil,
            aspect: has(GFlag.aspect) ? try cgFloat(offset + 56) : nil,
            startAngle: has(GFlag.startAngle) ? try cgFloat(offset + 64) : nil,
            endAngle: has(GFlag.endAngle) ? try cgFloat(offset + 72) : nil
        )
    }
}
#endif
