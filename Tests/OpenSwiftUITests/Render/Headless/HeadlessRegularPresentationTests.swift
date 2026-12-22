//
//  HeadlessRegularPresentationTests.swift
//  OpenSwiftUITests
//
//  How an iPad (a regular width) presents: a form sheet, a full-screen cover, a popover and a
//  confirmation dialog, against motu's SheetMotionProbe on the iPad Pro 11-inch (M4), capture
//  50951040719.

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) import OpenSwiftUI
import Testing

private struct RegularPresenter: View {
    @State private var sheet = false
    @State private var cover = false
    @State private var popover = false
    @State private var dialog = false
    @State private var acted = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear
                .frame(height: 65)
                .confirmationDialog("Dialog", isPresented: $dialog, titleVisibility: .visible) {
                    Button("First") { acted = "First" }
                    Button("Delete", role: .destructive) { acted = "Delete" }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("Presented by the probe")
                }
            Text("Source")
                .frame(width: 100, height: 20)
                .popover(isPresented: $popover) {
                    Text("Popover").padding(16)
                }
            Text("Acted \(acted)")
            Button("Show sheet") { sheet = true }
            Button("Show cover") { cover = true }
            Button("Show popover") { popover = true }
            Button("Show dialog") { dialog = true }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .sheet(isPresented: $sheet) { Presented(label: "Form") }
        .fullScreenCover(isPresented: $cover) { Presented(label: "Cover") }
        // As motu's renderer gives the app root an iPad's size classes.
        .environment(\.horizontalSizeClass, .regular)
    }
}

private struct Presented: View {
    var label: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label)
            Button("Done") { dismiss() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

// The headless host runs a whole view graph: OpenAttributeGraph cannot yet.
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessRegularPresentationTests {
    /// The iPad Pro 11-inch's window, as the oracle's probe ran in: 834 × 1210 at 2 pixels a point (a
    /// hairline is half a point), safe areas 24 and 20.
    private func renderer() -> _HeadlessRenderer {
        let renderer = _HeadlessRenderer(
            rootView: AnyView(RegularPresenter()),
            width: 834,
            height: 1210,
            scale: 2,
            safeArea: EdgeInsets(top: 24, leading: 0, bottom: 20, trailing: 0),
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
        for _ in 0 ..< 120 { _ = renderer.renderFrame(after: 0.016) }
    }

    /// A spring's progress at `t`, from rest at 0 to 1 (stiffness `k`, damping `c`, mass 1).
    static func spring(k: Double, c: Double, _ t: Double) -> Double {
        let omega = k.squareRoot(), zeta = c / (2 * omega)
        if zeta >= 1 { return 1 - (1 + omega * t) * exp(-omega * t) }
        let damped = omega * (1 - zeta * zeta).squareRoot()
        return 1 - exp(-zeta * omega * t) * (cos(damped * t) + zeta * omega / damped * sin(damped * t))
    }

    static func sheetSpring(_ t: Double) -> Double { spring(k: 1000.0 / 3, c: 2 * (1000.0 / 3).squareRoot(), t) }
    static func popoverIn(_ t: Double) -> Double { spring(k: 331.90, c: 29.15, t) }
    static func popoverOut(_ t: Double) -> Double { spring(k: 283.97, c: 28.65, t) }

    /// When a motion began: from the first frame that moved, how far it had moved on `curve`.
    private func begin(_ renderer: _HeadlessRenderer, curve: (Double) -> Double, progress: () -> CGFloat?) -> Double {
        while (progress() ?? 0) <= 0, renderer.currentTime < 3 {
            _ = renderer.renderFrame(after: 0.001)
        }
        let p = Double(progress() ?? 0)
        // Both curves rise monotonically to their first overshoot, well past the first frames.
        var low = 0.0, high = 0.15
        for _ in 0 ..< 60 {
            let t = (low + high) / 2
            if curve(t) < p { low = t } else { high = t }
        }
        return renderer.currentTime - low
    }

    @Test
    func aSheetIsAFormSheetInTheMiddleOfTheWindowAsTheOraclesIs() throws {
        let r = renderer()
        let root = try #require(item("Source", in: r)?.frame)
        try press("Show sheet", in: r)
        let start = try #require(item("Form", in: r)?.frame[1])
        // From the window's bottom edge: 925 below where it rests, at 285 (the first frame drawn
        // may have moved it already).
        #expect(start >= 1210, "the form sheet starts at \(start)")
        let began = begin(r, curve: Self.sheetSpring) { item("Form", in: r).map { (1210 - $0.frame[1]) / 925 } }
        for time in [0.033, 0.067, 0.1, 0.15, 0.2, 0.3] {
            _ = r.renderFrame(after: began + time - r.currentTime)
            let sheet = try #require(item("Form", in: r)?.frame[1])
            let shown = Double((1210 - sheet) / 925)
            #expect(abs(shown - Self.sheetSpring(time)) < 0.03, "form sheet at \(time) s: \(shown)")
        }
        settle(r)
        // At rest: 580 × 640 at 127, 285; its content from its top-leading corner.
        let form = try #require(item("Form", in: r)?.frame)
        #expect(abs(form[0] - 127) < 0.5 && abs(form[1] - 285) < 0.5, "the form sheet's content at \(form)")
        let items = r.renderFrame(after: 0).items
        #expect(items.contains { $0.frame == [127, 285, 580, 640] }, "no 580 × 640 card at 127, 285")
        // The presenter stays where it was, dimmed by black at 20 % over the whole window.
        #expect(item("Source", in: r)?.frame == root)
        let dims = items.filter { item in
            guard item.frame == [0, 0, 834, 1210], let color = item.color, color.red == 0 else { return false }
            return abs(Double(color.alpha) * Double(item.opacity) - 0.2) < 0.001
        }
        #expect(dims.count == 1)
        #expect(!r.accessibilityNodes().contains { $0.label == "Show sheet" })
        try press("Done", in: r)
        settle(r)
        #expect(item("Form", in: r) == nil)
    }

    @Test
    func aFullScreenCoverSlidesUpByTheWindowsHeightAsTheOraclesDoes() throws {
        let r = renderer()
        let root = try #require(item("Source", in: r)?.frame)
        try press("Show cover", in: r)
        let start = try #require(item("Cover", in: r)?.frame[1])
        // Its content under the window's top safe area, from 1210 lower.
        #expect(start > 1224 && start <= 1234, "the cover's content starts at \(start)")
        let began = begin(r, curve: Self.sheetSpring) { item("Cover", in: r).map { (1234 - $0.frame[1]) / 1210 } }
        for time in [0.033, 0.067, 0.1, 0.15, 0.2, 0.3] {
            _ = r.renderFrame(after: began + time - r.currentTime)
            let cover = try #require(item("Cover", in: r)?.frame[1])
            let shown = Double((1234 - cover) / 1210)
            #expect(abs(shown - Self.sheetSpring(time)) < 0.03, "cover at \(time) s: \(shown)")
        }
        settle(r)
        #expect(item("Cover", in: r)?.frame[1] == 24)
        #expect(item("Source", in: r)?.frame == root)
        #expect(!r.accessibilityNodes().contains { $0.label == "Show sheet" })
        try press("Done", in: r)
        settle(r)
        #expect(item("Cover", in: r) == nil)
    }

    @Test
    func aPopoverGrowsUnderItsSourceAsTheOraclesDoes() throws {
        let r = renderer()
        let source = try #require(item("Source", in: r)?.frame)
        // The popover's source: the 100 × 20 frame around the text, under the 24-point safe area and
        // the 65-point dialog source.
        let tip = (x: CGFloat(50), y: CGFloat(24 + 65 + 20))
        try press("Show popover", in: r)
        let began = begin(r, curve: Self.popoverIn) { item("Popover", in: r).map { CGFloat($0.opacity) } }
        for time in [0.033, 0.067, 0.1] {
            _ = r.renderFrame(after: began + time - r.currentTime)
            let opacity = try #require(item("Popover", in: r)?.opacity)
            #expect(abs(Double(opacity) - Self.popoverIn(time)) < 0.03, "popover's opacity at \(time) s: \(opacity)")
        }
        settle(r)
        // Its content 13 (the arrow) and 16 (its padding) under the source, centred on it.
        let text = try #require(item("Popover", in: r)?.frame)
        #expect(abs(text[1] - (tip.y + 13 + 16)) < 0.5, "the popover's text at \(text), the tip at \(tip)")
        #expect(abs(text[0] + text[2] / 2 - tip.x) < 0.5)
        // The presenter stays and is not dimmed; a touch outside dismisses it.
        #expect(item("Source", in: r)?.frame == source)
        #expect(!r.renderFrame(after: 0).items.contains { $0.frame == [0, 0, 834, 1210] && $0.color?.alpha ?? 0 > 0 })
        r.touch(.began, id: 1, at: CGPoint(x: 700, y: 900))
        r.touch(.ended, id: 1, at: CGPoint(x: 700, y: 900))
        let gone = begin(r, curve: Self.popoverOut) { item("Popover", in: r).map { 1 - CGFloat($0.opacity) } }
        for time in [0.033, 0.067, 0.1] {
            _ = r.renderFrame(after: gone + time - r.currentTime)
            let opacity = try #require(item("Popover", in: r)?.opacity)
            #expect(abs(1 - Double(opacity) - Self.popoverOut(time)) < 0.03, "popover's opacity at \(time) s: \(opacity)")
        }
        settle(r)
        #expect(item("Popover", in: r) == nil)
    }

    @Test
    func aConfirmationDialogIsAPopoverAsTheOraclesIs() throws {
        let r = renderer()
        try press("Show dialog", in: r)
        settle(r)
        // Under its 834 × 65 source (bottom edge at 89), 304 wide and centred: from 265, 102.
        let title = try #require(item("Dialog", in: r)?.frame)
        let message = try #require(item("Presented by the probe", in: r)?.frame)
        #expect(abs(title[1] - (102 + 14.5)) < 1, "the title at \(title)")
        #expect(abs(message[1] - (102 + 36.5)) < 1, "the message at \(message)")
        #expect(abs(title[0] + title[2] / 2 - 417) < 0.5)
        let first = try #require(item("First", in: r)?.frame)
        let delete = try #require(item("Delete", in: r)?.frame)
        // Each action 57 tall under a hairline, from 77; no cancel action.
        #expect(abs(first[1] + first[3] / 2 - (102 + 77 + 0.5 + 28.5)) < 1, "First at \(first)")
        #expect(abs(delete[1] - first[1] - 57.5) < 0.5, "Delete at \(delete)")
        #expect(abs(first[0] + first[2] / 2 - 417) < 0.5)
        #expect(item("Cancel", in: r) == nil)
        let wide = r.renderFrame(after: 0).items.filter { abs($0.frame[2] - 304) < 1 }.map(\.frame)
        #expect(r.renderFrame(after: 0).items.contains { $0.frame == [265, 102, 304, 192] }, "no 304 × 192 dialog at 265, 102: \(wide)")
        try press("Delete", in: r)
        settle(r)
        #expect(item("Dialog", in: r) == nil)
        #expect(item("Acted Delete", in: r) != nil)
    }
}
#endif
