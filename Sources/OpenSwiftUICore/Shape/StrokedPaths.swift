//
//  StrokedPaths.swift
//  OpenSwiftUICore
//
//  Status: Non-Darwin only.

#if !canImport(CoreGraphics)
import Foundation

/// The outlines of the strokes last asked for: a view drawn again strokes the path it had (a chart's line of a thousand
/// points, while the page it is on slides in).
final class StrokedPaths: @unchecked Sendable {
    static let shared = StrokedPaths()

    private struct Entry {
        /// Kept, so that its box is no other path's, and is copied before it is written to.
        var path: Path
        var style: StrokeStyle
        var outline: Path
    }

    private static let limit = 256
    private let lock = NSLock()
    /// Those asked for lately, and those before: when the first are many, the second are let go.
    private var last: [ObjectIdentifier: [Entry]] = [:]
    private var current: [ObjectIdentifier: [Entry]] = [:]
    private var count = 0

    func path(_ path: Path, _ style: StrokeStyle) -> Path {
        guard case let .path(box) = path.storage else { return PathStroker(style: style).stroke(path) }
        let id = ObjectIdentifier(box)
        lock.lock()
        defer { lock.unlock() }
        if let kept = current[id]?.first(where: { $0.style == style }) { return kept.outline }
        let entry = last[id]?.first { $0.style == style }
            ?? Entry(path: path, style: style, outline: PathStroker(style: style).stroke(path))
        if count >= Self.limit {
            last = current
            current = [:]
            count = 0
        }
        current[id, default: []].append(entry)
        count += 1
        return entry.outline
    }
}
#endif
