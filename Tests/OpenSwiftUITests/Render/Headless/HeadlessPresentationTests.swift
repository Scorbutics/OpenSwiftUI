//
//  HeadlessPresentationTests.swift
//  OpenSwiftUITests

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) import OpenSwiftUI
import Testing

private struct Presenter: View {
    @State private var sheet = false
    @State private var alert = false
    @State private var acted = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Root")
            Text("Acted \(acted)")
            Button("Present") { sheet = true }
            Button("Alert") { alert = true }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding()
        .sheet(isPresented: $sheet) { SheetContent() }
        .alert("Title", isPresented: $alert) {
            Button("OK") { acted += 1 }
        } message: {
            Text("Message")
        }
    }
}

private struct SheetContent: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading) {
            Text("Sheet")
            Button("Done") { dismiss() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

// The headless host runs a whole view graph: OpenAttributeGraph cannot yet.
private struct MenuOverSheet: View {
    var inBar: Bool
    @State private var isShown = false

    private var menu: some View {
        Menu("More") { Button("Settings") { isShown = true } }
    }

    var body: some View {
        TabView {
            NavigationStack {
                VStack { if !inBar { menu } }
                    .toolbar { ToolbarItem(placement: .automatic) { if inBar { menu } } }
            }
            .tabItem { Text("Tab") }
        }
        .sheet(isPresented: $isShown) { Text("Sheet") }
        .environment(\.horizontalSizeClass, .compact)
    }
}

@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessPresentationTests {
    /// An iPhone 17's window, as the oracle's motion probes ran in: 402 × 874, safe areas 62 and 34.
    private func renderer<V: View>(_ view: V) -> _HeadlessRenderer {
        let renderer = _HeadlessRenderer(
            // As motu's renderer gives an iPhone's app root its size classes (the environment's
            // default is regular, an iPad's).
            rootView: AnyView(view.environment(\.horizontalSizeClass, .compact)),
            width: 402,
            height: 874,
            scale: 1,
            safeArea: EdgeInsets(top: 62, leading: 0, bottom: 34, trailing: 0)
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

    /// When a motion began, as the oracle's start was found (its samples fitted to the spring): from
    /// the first frame that moved, and how far it had moved (`progress`, 0 to 1) on a critically damped
    /// spring of that `response`. The renderer's frames come at its own times, so the frame before the
    /// first that moved can be milliseconds from the start.
    private func begin(
        _ renderer: _HeadlessRenderer,
        response: Double,
        progress: () -> CGFloat?
    ) -> Double {
        while (progress() ?? 0) <= 0, renderer.currentTime < 3 {
            _ = renderer.renderFrame(after: 0.001)
        }
        let omega = 2 * Double.pi / response
        // Solved for t: 1 − (1 + ωt)·e^(−ωt) = p, by bisection (it rises monotonically).
        let p = Double(progress() ?? 0)
        var low = 0.0, high = 1.0
        for _ in 0 ..< 60 {
            let t = (low + high) / 2
            if 1 - (1 + omega * t) * exp(-omega * t) < p { low = t } else { high = t }
        }
        return renderer.currentTime - low
    }

    static let sheetResponse = 2 * Double.pi * (3.0 / 1000).squareRoot()
    static let alertResponse = 2 * Double.pi / (522.35).squareRoot()

    private func settle(_ renderer: _HeadlessRenderer) {
        for _ in 0 ..< 90 { _ = renderer.renderFrame(after: 0.016) }
    }

    /// The oracle's sheet sliding in (motu's SheetMotionProbe, capture 50736231446): the sheet's and
    /// the presenter's progress 33, 67, 100, 150, 200 and 300 ms after they start to move, on a
    /// critically damped spring of response 0.344 s (each fits it within 0.25 %).
    static let oracleSheetIn: [(time: Double, progress: CGFloat)] = [
        (0.033, 0.115), (0.067, 0.347), (0.1, 0.545), (0.15, 0.761), (0.2, 0.883), (0.3, 0.973),
    ]

    /// The oracle's sheet sliding out, and the presenter coming back (capture 50736231446).
    static let oracleSheetOut: [(time: Double, progress: CGFloat)] = [
        (0.033, 0.125), (0.067, 0.343), (0.1, 0.54), (0.15, 0.756), (0.2, 0.878), (0.3, 0.973),
    ]

    /// The oracle's alert fading in, and growing smaller (capture 50736231446: its opacity and its
    /// width, alike, on a critically damped spring of response 0.275 s). Its first frames came late (the
    /// alert is built as it is presented): from 67 ms.
    static let oracleAlertIn: [(time: Double, progress: CGFloat)] = [
        (0.067, 0.441), (0.1, 0.658), (0.15, 0.854), (0.2, 0.941), (0.3, 0.992),
    ]

    /// The oracle's alert fading out (capture 50736231446: its opacity).
    static let oracleAlertOut: [(time: Double, progress: CGFloat)] = [
        (0.033, 0.17), (0.067, 0.454), (0.1, 0.667), (0.15, 0.854), (0.2, 0.941), (0.3, 0.991),
    ]

    @Test
    func aSheetSlidesUpAsTheOraclesDoesAndThePresenterRecedes() throws {
        let r = renderer(Presenter())
        let root = try #require(item("Root", in: r)?.frame)
        #expect(item("Sheet", in: r) == nil)
        try press("Present", in: r)
        let start = try #require(item("Sheet", in: r)?.frame[1])
        let began = begin(r, response: Self.sheetResponse) { item("Sheet", in: r).map { (start - $0.frame[1]) / (start - 72) } }
        // At rest the sheet's content starts 10 points under the top safe area, and the presenter is
        // scaled to leave 16 points each side, its top at the safe area.
        let scale: CGFloat = 370 / 402
        let rest: CGFloat = 72
        let receded = (x: 16 + root[0] * scale, y: 62 + root[1] * scale)
        #expect(start >= 874)
        for (time, progress) in Self.oracleSheetIn {
            _ = r.renderFrame(after: began + time - r.currentTime)
            let sheet = try #require(item("Sheet", in: r)?.frame[1])
            let presenter = try #require(item("Root", in: r)?.frame)
            let shown = (start - sheet) / (start - rest)
            let recede = (presenter[1] - root[1]) / (receded.y - root[1])
            #expect(abs(shown - progress) < 0.03, "sheet at \(time) s: \(shown), the oracle's \(progress)")
            #expect(abs(recede - progress) < 0.03, "presenter at \(time) s: \(recede), the oracle's \(progress)")
        }
        settle(r)
        let sheetRest = try #require(item("Sheet", in: r)?.frame[1])
        #expect(abs(sheetRest - rest) < 0.5, "the sheet rests at \(sheetRest)")
        let presenter = try #require(item("Root", in: r)?.frame)
        #expect(abs(presenter[0] - receded.x) < 0.5)
        #expect(abs(presenter[1] - receded.y) < 0.5)
        // Its background goes back with it, whatever the app paints: 16 points from each side, its top at 62.
        let page = try #require(r.renderFrame(after: 0).items.first { $0.color?.red == 1 && abs($0.frame[0] - 16) < 0.5 }?.path)
        #expect(page.contains("C24.32 62.126 26.041 62 33.952 62 L368.048 62"))
        // The receded presenter is dimmed by black at 12 %, over the whole window.
        let dims = r.renderFrame(after: 0).items.filter { item in
            guard item.frame == [0, 0, 402, 874], let color = item.color, color.red == 0 else { return false }
            let alpha = Double(color.alpha) * Double(item.opacity)
            return abs(alpha - 0.12) < 0.001
        }
        #expect(dims.count == 1)
        // The presenter is not read or touched under the sheet.
        #expect(!r.accessibilityNodes().contains { $0.label == "Present" })
    }

    @Test
    func aDismissedSheetSlidesDownAsTheOraclesDoes() throws {
        let r = renderer(Presenter())
        let root = try #require(item("Root", in: r)?.frame)
        try press("Present", in: r)
        settle(r)
        let rest = try #require(item("Sheet", in: r)?.frame[1])
        let receded = try #require(item("Root", in: r)?.frame[1])
        // Dismissed from inside: the environment's dismiss sets the binding back.
        try press("Done", in: r)
        let began = begin(r, response: Self.sheetResponse) { item("Sheet", in: r).map { ($0.frame[1] - rest) / (874 - 72) } }
        for (time, progress) in Self.oracleSheetOut {
            _ = r.renderFrame(after: began + time - r.currentTime)
            let sheet = try #require(item("Sheet", in: r)?.frame[1], "sheet gone at \(time) s")
            let presenter = try #require(item("Root", in: r)?.frame[1])
            let hidden = (sheet - rest) / (874 - 72)
            let back = (receded - presenter) / (receded - root[1])
            #expect(abs(hidden - progress) < 0.03, "sheet at \(time) s: \(hidden), the oracle's \(progress)")
            #expect(abs(back - progress) < 0.03, "presenter at \(time) s: \(back), the oracle's \(progress)")
        }
        settle(r)
        #expect(item("Sheet", in: r) == nil)
        #expect(item("Root", in: r)?.frame == root)
        #expect(r.accessibilityNodes().contains { $0.label == "Present" })
    }

    @Test
    func anAlertFadesInSmallerAsTheOraclesDoes() throws {
        let r = renderer(Presenter())
        try press("Alert", in: r)
        let began = begin(r, response: Self.alertResponse) { item("Title", in: r).map { CGFloat($0.opacity) } }
        var samples: [(time: Double, progress: CGFloat, item: _HeadlessSnapshot.Item)] = []
        for (time, progress) in Self.oracleAlertIn {
            _ = r.renderFrame(after: began + time - r.currentTime)
            samples.append((time, progress, try #require(item("Title", in: r))))
        }
        settle(r)
        let rest = try #require(item("Title", in: r))
        #expect(rest.opacity == 1)
        // Centered in the window.
        #expect(abs(rest.frame[0] + rest.frame[2] / 2 - 201) <= 1)
        for (time, progress, title) in samples {
            // Its opacity from 0 to 1, its size from 1.2 times its own to its own, on one spring.
            let shown = CGFloat(title.opacity)
            let shrunk = (1.2 - title.frame[2] / rest.frame[2]) / 0.2
            #expect(abs(shown - progress) < 0.03, "opacity at \(time) s: \(shown), the oracle's \(progress)")
            #expect(abs(shrunk - progress) < 0.03, "size at \(time) s: \(shrunk), the oracle's \(progress)")
        }
        // The presenter is not read or touched under the alert; the alert is.
        let labels = r.accessibilityNodes().compactMap(\.label)
        #expect(!labels.contains("Present"))
        #expect(labels.contains("OK"))
    }

    @Test
    func anAlertsButtonActsAndTheAlertFadesOutAsTheOraclesDoes() throws {
        let r = renderer(Presenter())
        try press("Alert", in: r)
        settle(r)
        let rest = try #require(item("Title", in: r))
        try press("OK", in: r)
        let began = begin(r, response: Self.alertResponse) { item("Title", in: r).map { 1 - CGFloat($0.opacity) } }
        for (time, progress) in Self.oracleAlertOut {
            _ = r.renderFrame(after: began + time - r.currentTime)
            let title = try #require(item("Title", in: r), "alert gone at \(time) s")
            let hidden = 1 - CGFloat(title.opacity)
            #expect(abs(hidden - progress) < 0.03, "opacity at \(time) s: \(hidden), the oracle's \(progress)")
            // It fades out as it is, at its own size.
            #expect(abs(title.frame[2] - rest.frame[2]) < 0.5)
        }
        settle(r)
        #expect(item("Title", in: r) == nil)
        #expect(item("Acted 1", in: r) != nil)
    }

    @Test
    func aViewSizedToFitDrawsWhatItPresentsNoMoreThanTheOraclesSnapshotDoes() {
        let r = _HeadlessRenderer(
            rootView: AnyView(Text("Root").sheet(isPresented: .constant(true)) { Text("Sheet") }),
            width: 402
        )
        let snapshot = r.render()
        #expect(snapshot.items.contains { $0.text == "Root" })
        #expect(!snapshot.items.contains { $0.text == "Sheet" })
    }

    /// A menu whose action presents a sheet closes, wherever it was opened from.
    @Test(arguments: [false, true])
    func aMenuThatPresentsASheetCloses(inBar: Bool) throws {
        let r = _HeadlessRenderer(rootView: AnyView(MenuOverSheet(inBar: inBar)), width: 402, height: 874, scale: 1)
        r.enableAccessibility()
        for name in ["More", "Settings"] {
            for _ in 0 ..< 20 { _ = r.renderFrame(after: 0.05) }
            let button = try #require(r.accessibilityNodes().first { $0.label == name }?.id)
            #expect(r.performAccessibilityAction(on: button))
        }
        for _ in 0 ..< 40 { _ = r.renderFrame(after: 0.05) }
        let texts = r.render().items.compactMap(\.text)
        #expect(texts.contains("Sheet") && !texts.contains("Settings"))
    }

    /// FileManager's "Add" (motu's run 52137570800): the menu of a bar's symbol is 8 from the window's edge, under the bar.
    @Test
    func aMenuOfABarsSymbolHangsFromTheBarsEnd() throws {
        let page = NavigationStack {
            Color.clear.toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu { Button("Settings") {} } label: { Image(systemName: "plus").accessibilityLabel(Text("Add")) }
                }
            }
        }
        let r = _HeadlessRenderer(rootView: AnyView(page), width: 402, height: 874, scale: 1)
        r.enableAccessibility()
        for _ in 0 ..< 20 { _ = r.renderFrame(after: 0.05) }
        let button = try #require(r.accessibilityNodes().first { $0.label == "Add" })
        #expect(r.performAccessibilityAction(on: button.id))
        for _ in 0 ..< 40 { _ = r.renderFrame(after: 0.05) }
        let row = try #require(r.accessibilityNodes().first { $0.label == "Settings" }?.frame)
        let bar = try #require(button.frame)
        #expect(abs(row[0] + row[2] - 394) <= 0.5 && abs(row[2] - 250) <= 0.5, "\(row)")
        #expect(abs(row[1] - (bar[1] + bar[3] / 2 + 22)) <= 1, "\(bar) \(row)")
    }
}
#endif
