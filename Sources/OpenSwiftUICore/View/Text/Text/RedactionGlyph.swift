//
//  RedactionGlyph.swift
//  OpenSwiftUICore
//
//  Written from observed outputs and public documentation (MIT).

package import Foundation

/// The glyph text redacted as a placeholder is set in, one per character (ResolvedText.swift): the
/// system font's, drawn as a rounded bar. Off Apple platforms no font has it, so its advance and
/// its bar are given here.
///
/// The oracle (LabProbes.RedactionProbe, capture 50366031579) sets it 0.4885 em wide plus the system
/// font's tracking at that size (the SF Pro tracking table of the Human Interface Guidelines), the
/// bar on the baseline, 0.72 em tall, its corners rounded 0.145 em, in the text's colour at 16 %.
package enum RedactionGlyph {
    package static let scalar: Unicode.Scalar = "\u{100BB7}"

    /// Whether `text` is set only in the redaction glyph.
    package static func isRedacted(_ text: some StringProtocol) -> Bool {
        !text.isEmpty && text.unicodeScalars.allSatisfy { $0 == scalar }
    }

    package static func advance(pointSize: CGFloat) -> CGFloat {
        0.4885 * pointSize + tracking(pointSize: pointSize)
    }

    package static let barHeight: CGFloat = 0.72
    package static let cornerRadius: CGFloat = 0.145
    package static let opacity: Float = 0.16

    /// SF Pro's tracking, in points, by point size (Human Interface Guidelines, Typography).
    private static let trackingTable: [(size: CGFloat, tracking: CGFloat)] = [
        (6, 0.24), (7, 0.23), (8, 0.21), (9, 0.17), (10, 0.12), (11, 0.06), (12, 0), (13, -0.08),
        (14, -0.15), (15, -0.23), (16, -0.31), (17, -0.43), (18, -0.44), (19, -0.45), (20, -0.45),
        (21, -0.36), (22, -0.26), (23, -0.10), (24, 0.07), (25, 0.15), (26, 0.22), (27, 0.29),
        (28, 0.38), (29, 0.40), (30, 0.40), (31, 0.39), (32, 0.41), (33, 0.40), (34, 0.40),
        (35, 0.38), (36, 0.37),
    ]

    static func tracking(pointSize: CGFloat) -> CGFloat {
        let table = trackingTable
        guard pointSize > table[0].size else { return table[0].tracking }
        guard pointSize < table[table.count - 1].size else { return table[table.count - 1].tracking }
        let upper = table.firstIndex { $0.size >= pointSize }!
        let a = table[upper - 1], b = table[upper]
        return a.tracking + (b.tracking - a.tracking) * (pointSize - a.size) / (b.size - a.size)
    }
}
