//
//  HeadlessCompactPresentationTests.swift
//  OpenSwiftUITests
//
//  How an iPhone (a compact width) presents a full-screen cover, a popover (a page sheet) and a
//  confirmation dialog (an action sheet), and how a page sheet's corners clip it, against motu's
//  SheetMotionProbe on the iPhone, capture 50951040719.

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) import OpenSwiftUI
import Testing

private struct CompactPresenter: View {
    @State private var sheet = false
    @State private var cover = false
    @State private var popover = false
    @State private var dialog = false
    @State private var plain = false
    @State private var acted = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Source")
                .popover(isPresented: $popover) {
                    VStack(alignment: .leading, spacing: 12) {
                        Color.orange.frame(width: 24, height: 24)
                        Text("Popover")
                    }
                    .padding()
                }
            Text("Acted \(acted)")
            Button("Show sheet") { sheet = true }
            Button("Show cover") { cover = true }
            Button("Show popover") { popover = true }
            Button("Show dialog") { dialog = true }
            Button("Show plain") { plain = true }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .sheet(isPresented: $sheet) { Color.green.ignoresSafeArea() }
        .fullScreenCover(isPresented: $cover) { CompactCover() }
        .confirmationDialog("Dialog", isPresented: $dialog, titleVisibility: .visible) {
            Button("First") { acted = "First" }
            Button("Delete", role: .destructive) { acted = "Delete" }
            Button("Stop", role: .cancel) { acted = "Stop" }
        } message: {
            Text("Presented by the probe")
        }
        .confirmationDialog("Hidden", isPresented: $plain) {
            Button("Only") { acted = "Only" }
        }
        .environment(\.horizontalSizeClass, .compact)
    }
}

private struct CompactCover: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Cover")
            Button("Done") { dismiss() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

// The headless host runs a whole view graph: OpenAttributeGraph cannot yet.
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessCompactPresentationTests {
    /// The iPhone's window, as the oracle's probe ran in: 402 × 874 at 3 pixels a point, safe areas 62
    /// and 34.
    private func renderer() -> _HeadlessRenderer {
        let renderer = _HeadlessRenderer(
            rootView: AnyView(CompactPresenter()),
            width: 402,
            height: 874,
            scale: 3,
            safeArea: EdgeInsets(top: 62, leading: 0, bottom: 34, trailing: 0),
            touches: true
        )
        renderer.enableAccessibility()
        _ = renderer.render()
        return renderer
    }

    private func press(_ label: String, in renderer: _HeadlessRenderer) throws {
        let id = try #require(
            renderer.accessibilityNodes().first { $0.label == label && $0.actionable }?.id,
            "no \(label) to press in \(renderer.accessibilityNodes().compactMap(\.label))"
        )
        #expect(renderer.performAccessibilityAction(on: id))
    }

    private func item(_ text: String, in renderer: _HeadlessRenderer) -> _HeadlessSnapshot.Item? {
        renderer.renderFrame(after: 0).items.first { $0.text == text }
    }

    private func settle(_ renderer: _HeadlessRenderer) {
        for _ in 0 ..< 90 { _ = renderer.renderFrame(after: 0.016) }
    }

    /// Follows a motion through the oracle's samples: from the first frame that moved, how far it had
    /// moved on a critically damped spring of that `response` says when it began.
    private func follow(
        _ renderer: _HeadlessRenderer,
        response: Double,
        oracle: [(time: Double, progress: Double)],
        progress: () -> CGFloat?
    ) throws {
        while (progress() ?? 0) <= 0, renderer.currentTime < 6 { _ = renderer.renderFrame(after: 0.001) }
        let omega = 2 * Double.pi / response, p = Double(progress() ?? 0)
        var low = 0.0, high = 1.0
        for _ in 0 ..< 60 {
            let t = (low + high) / 2
            if 1 - (1 + omega * t) * exp(-omega * t) < p { low = t } else { high = t }
        }
        let began = renderer.currentTime - low
        for (time, expected) in oracle {
            _ = renderer.renderFrame(after: began + time - renderer.currentTime)
            let shown = Double(try #require(progress(), "gone at \(time) s"))
            #expect(abs(shown - expected) < 0.03, "at \(time) s: \(shown), the oracle's \(expected)")
        }
    }

    static let sheetResponse = 2 * Double.pi * (3.0 / 1000).squareRoot()
    static let dialogResponse = 2 * Double.pi / (522.35).squareRoot()

    /// The oracle's cover sliding in and out: its view's progress at sampled frames, seconds from the
    /// fitted start (within 0.3 % and 1.2 % of the sheet's spring).
    static let oracleCoverIn = [
        (time: 0.0422, progress: 0.183), (0.0755, 0.401), (0.1088, 0.591), (0.1422, 0.733), (0.1922, 0.865), (0.2422, 0.935),
    ]
    static let oracleCoverOut = [
        (time: 0.0449, progress: 0.190), (0.0782, 0.421), (0.1116, 0.602), (0.1449, 0.737), (0.1949, 0.872),
    ]
    /// The oracle's popover sliding out, a page sheet's (within 0.2 % of its spring).
    static let oraclePopoverOut = [
        (time: 0.0357, progress: 0.139), (0.0690, 0.359), (0.1024, 0.558), (0.1357, 0.708), (0.1857, 0.852), (0.2357, 0.928),
    ]
    /// The oracle's dialog sliding in (its first frame, sampled late, left out) and out (within 0.3 % of the
    /// alert's spring).
    static let oracleDialogIn = [
        (time: 0.0499, progress: 0.318), (0.0832, 0.570), (0.1165, 0.747), (0.1499, 0.857),
    ]
    static let oracleDialogOut = [
        (time: 0.0298, progress: 0.149), (0.0631, 0.423), (0.0965, 0.647), (0.1298, 0.796), (0.1798, 0.916),
    ]

    @Test
    func aCoverSlidesOverTheWindowAsTheOraclesDoes() throws {
        let r = renderer()
        let root = try #require(item("Source", in: r)?.frame)
        try press("Show cover", in: r)
        try follow(r, response: Self.sheetResponse, oracle: Self.oracleCoverIn) {
            item("Cover", in: r).map { (62 + 874 - $0.frame[1]) / 874 }
        }
        settle(r)
        // Its content under the top safe area; the presenter where it was, not read.
        #expect(item("Cover", in: r)?.frame[1] == 62)
        // On the system background, white in light mode (the oracle's hosting view: rgba(1, 1, 1, 1)).
        let back = r.renderFrame(after: 0).items.last { $0.frame == [0, 0, 402, 874] }?.color
        #expect(back.map { [$0.red, $0.green, $0.blue, $0.alpha] } == [1, 1, 1, 1], "\(String(describing: back))")
        #expect(item("Source", in: r)?.frame == root)
        #expect(!r.accessibilityNodes().contains { $0.label == "Show cover" })
        try press("Done", in: r)
        try follow(r, response: Self.sheetResponse, oracle: Self.oracleCoverOut) {
            item("Cover", in: r).map { ($0.frame[1] - 62) / 874 }
        }
        settle(r)
        #expect(item("Cover", in: r) == nil)
    }

    @Test
    func aPageSheetsTopCornersClipItsContentAsTheOraclesDo() throws {
        let r = renderer()
        try press("Show sheet", in: r)
        settle(r)
        // The oracle's sheet, at 0, 72, 402 × 802, is in a container of corner 10 masked to its top two
        // corners, which clips: content that fills it to its edges is rounded at the top alone.
        let green = try #require(r.renderFrame(after: 0).items.first { item in
            guard let color = item.color else { return false }
            return color.green > 0.4 && color.red < color.green / 2 && color.blue < color.green / 1.5
        }, "no green content")
        let path = try #require(green.clips?.first?.path ?? green.path, "the content is not clipped: \(green)")
        let numbers = path.split(whereSeparator: { " MLQCZ,".contains($0) }).compactMap { Double($0) }
        let points = stride(from: 0, to: numbers.count - 1, by: 2).map { (x: numbers[$0], y: numbers[$0 + 1]) }
        func near(_ x: Double, _ y: Double) -> Bool { points.contains { hypot($0.x - x, $0.y - y) < 2 } }
        #expect(abs((points.map(\.y).min() ?? 0) - 72) < 0.5, "\(path)")
        #expect(!near(0, 72) && !near(402, 72), "a square top corner: \(path)")
        // Its curves reach 10 to 16 points along each edge (a continuous corner of 10: 15.3).
        #expect(points.contains { abs($0.y - 72) < 0.1 && $0.x > 9 && $0.x < 16.5 }, "\(path)")
        // Square and past the window's bottom edge, so nothing is cut there.
        let bottom = points.map(\.y).max() ?? 0
        #expect(bottom >= 874 && near(0, bottom) && near(402, bottom), "\(path)")
    }

    @Test
    func aPopoverIsAPageSheetWithItsContentInTheMiddleAsTheOraclesIs() throws {
        let r = renderer()
        try press("Show popover", in: r)
        settle(r)
        // The oracle's marker, over its text in padding, at 167.67, 427.67: its text is 67 points wide,
        // and the two are in the middle of the sheet's 402 × 768 over the bottom safe area.
        let text = try #require(item("Popover", in: r)?.frame)
        let marker = try #require(
            r.renderFrame(after: 0).items.first { abs($0.frame[2] - 24) < 0.01 && abs($0.frame[3] - 24) < 0.01 }?.frame
        )
        #expect(abs(marker[0] - 167.67) < 1 && abs(marker[1] - 427.67) < 0.7, "the marker at \(marker)")
        #expect(abs(text[0] - 167.67) < 1 && abs(text[1] - 463.67) < 0.7, "the text at \(text)")
        // The presenter receded, as under a sheet: scaled to 370 of 402.
        let source = try #require(item("Source", in: r)?.frame)
        #expect(abs(source[0] - 16) < 0.5, "the presenter's text at \(source)")
    }

    @Test
    func aPopoverSlidesOutAsTheOraclesDoes() throws {
        // Dismissed by its binding, as the probe's is.
        final class Shown: ObservableObject { @Published var popover = true }
        struct Bound: View {
            @ObservedObject var shown: Shown
            var body: some View {
                Text("Source").popover(isPresented: $shown.popover) { Text("Popover") }
                    .environment(\.horizontalSizeClass, .compact)
            }
        }
        let shown = Shown()
        let r = _HeadlessRenderer(
            rootView: AnyView(Bound(shown: shown)), width: 402, height: 874, scale: 3,
            safeArea: EdgeInsets(top: 62, leading: 0, bottom: 34, trailing: 0)
        )
        _ = r.render()
        settle(r)
        let rest = try #require(item("Popover", in: r)?.frame[1])
        shown.popover = false
        try follow(r, response: Self.sheetResponse, oracle: Self.oraclePopoverOut) {
            item("Popover", in: r).map { ($0.frame[1] - rest) / 802 }
        }
        settle(r)
        #expect(item("Popover", in: r) == nil)
    }

    @Test
    func aConfirmationDialogIsAnActionSheetAsTheOraclesIs() throws {
        let r = renderer()
        let root = try #require(item("Source", in: r)?.frame)
        try press("Show dialog", in: r)
        try follow(r, response: Self.dialogResponse, oracle: Self.oracleDialogIn) {
            // The title 14.33 under the card's top, from 874 to 583.33.
            item("Dialog", in: r).map { (874 + 14.33 - $0.frame[1]) / 290.67 }
        }
        settle(r)
        func middle(_ text: String) throws -> (x: CGFloat, y: CGFloat) {
            let frame = try #require(item(text, in: r), "no \(text)").frame
            return (frame[0] + frame[2] / 2, frame[1] + frame[3] / 2)
        }
        // The oracle's labels: the title at 597.67 and the message at 619.67, 16 tall; the actions'
        // rows from 660.67 and 718, and the cancel one's from 783, 57 tall. All centred at 201.
        for (text, y) in [("Dialog", 605.67), ("Presented by the probe", 627.67), ("First", 689.17), ("Delete", 746.5), ("Stop", 811.5)] {
            let at = try middle(text)
            #expect(abs(at.x - 201) < 0.5 && abs(at.y - y) < 0.7, "\(text) centred at \(at), the oracle's \(y)")
        }
        let items = r.renderFrame(after: 0).items
        func card(_ frame: [CGFloat]) -> Bool {
            items.contains { item in zip(item.frame, frame).allSatisfy { abs($0 - $1) < 0.4 } }
        }
        let wide = items.filter { abs($0.frame[2] - 386) < 1 }.map(\.frame)
        #expect(card([8, 583.33, 386, 191.67]), "no 386 × 191.67 card at 8, 583.33: \(wide)")
        #expect(card([8, 783, 386, 57]), "no 386 × 57 cancel card at 8, 783: \(wide)")
        // The presenter stays, dimmed by black at 20 % over the whole window, and is not read.
        #expect(item("Source", in: r)?.frame == root)
        let dims = items.filter { item in
            guard item.frame == [0, 0, 402, 874], let color = item.color, color.red == 0 else { return false }
            return abs(Double(color.alpha) * Double(item.opacity) - 0.2) < 0.001
        }
        #expect(dims.count == 1)
        let labels = r.accessibilityNodes().compactMap(\.label)
        #expect(!labels.contains("Show dialog"))
        // Its own cancel action stands for the standard one, and each action is read once.
        #expect(!labels.contains("Cancel"))
        for label in ["First", "Delete", "Stop"] { #expect(labels.filter { $0 == label }.count == 1, "\(labels)") }
        try press("Delete", in: r)
        try follow(r, response: Self.dialogResponse, oracle: Self.oracleDialogOut) {
            item("Dialog", in: r).map { ($0.frame[1] - 597.67) / 290.67 }
        }
        settle(r)
        #expect(item("Dialog", in: r) == nil)
        #expect(item("Acted Delete", in: r) != nil)
    }

    @Test
    func aDialogsCancelActionActsAndATouchAroundItDismissesIt() throws {
        let r = renderer()
        try press("Show dialog", in: r)
        settle(r)
        try press("Stop", in: r)
        settle(r)
        #expect(item("Dialog", in: r) == nil)
        #expect(item("Acted Stop", in: r) != nil)
        try press("Show dialog", in: r)
        settle(r)
        r.touch(.began, id: 1, at: CGPoint(x: 200, y: 300))
        r.touch(.ended, id: 1, at: CGPoint(x: 200, y: 300))
        settle(r)
        #expect(item("Dialog", in: r) == nil)
        #expect(r.accessibilityNodes().contains { $0.label == "Show dialog" })
    }

    @Test
    func aDialogWithoutACancelActionHasTheStandardOne() throws {
        let r = renderer()
        try press("Show plain", in: r)
        settle(r)
        // Its title hidden (automatic visibility), it is one action and the standard cancel one.
        #expect(item("Hidden", in: r) == nil)
        let only = try #require(item("Only", in: r)?.frame)
        #expect(abs(only[1] + only[3] / 2 - 746.5) < 0.7, "Only at \(only)")
        try press("Cancel", in: r)
        settle(r)
        #expect(item("Only", in: r) == nil)
        #expect(item("Acted ", in: r) != nil)
    }
}
#endif
