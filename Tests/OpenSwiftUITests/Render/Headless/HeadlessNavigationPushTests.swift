//
//  HeadlessNavigationPushTests.swift
//  OpenSwiftUITests

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) import OpenSwiftUI
import Testing

private final class Counter: ObservableObject {
    @Published var count = 0
}

private struct Home: View {
    @StateObject private var counter = Counter()

    var body: some View {
        NavigationView {
            VStack {
                Text("Count \(counter.count)")
                Button("Add") { counter.count += 1 }
                NavigationLink(destination: Details()) { Text("Open") }
            }
            .navigationBarHidden(true)
        }
    }
}

private struct Details: View {
    @Environment(\.presentationMode) private var presentationMode

    var body: some View {
        VStack {
            Text("Details")
            Button("Close") { presentationMode.wrappedValue.dismiss() }
        }
    }
}

private struct Bound: View {
    @State var active = true

    var body: some View {
        NavigationStack {
            VStack {
                Text(active ? "Active" : "Inactive")
                NavigationLink(destination: Text("Pushed"), isActive: $active) { Text("Open") }
            }
            .navigationTitle("Root")
        }
    }
}

/// A link with no label of its own, pushed by a button in the bar (iOS 13's way to push from code).
private struct FromTheBar: View {
    @State private var shows = false

    var body: some View {
        NavigationView {
            VStack {
                NavigationLink(destination: Text("Pushed"), isActive: $shows) {}
                Text("Root")
            }
            .navigationBarTitle(Text("Title"))
            .navigationBarItems(trailing: Button("Go") { shows = true })
        }
    }
}

/// Links told apart by their tags, one selection for all of them, each spelled another way.
private struct Tagged: View {
    @State private var chosen: Int?
    @State private var shows = false

    var body: some View {
        NavigationView {
            VStack {
                Text(chosen.map { "Chosen \($0)" } ?? "None")
                NavigationLink("One", tag: 1, selection: $chosen) { Text("First") }
                NavigationLink("Two", destination: Text("Second"), tag: 2, selection: $chosen)
                NavigationLink(tag: 3, selection: $chosen, destination: { Text("Third") }, label: { Text("Three") })
                NavigationLink("Four", isActive: $shows) { Text("Fourth") }
            }
            .navigationBarHidden(true)
        }
    }
}

/// Tabs chosen from code: only the tab view reads the selection, through an optional binding.
private struct Tabs: View {
    @State private var tab = 0

    var body: some View {
        VStack {
            TabView(selection: $tab) {
                Text("First").tag(0).tabItem { Text("One") }
                Text("Second").tag(1).tabItem { Text("Two") }
            }
            Button("Go") { tab = 1 }
        }
    }
}

// The headless host runs a whole view graph: OpenAttributeGraph cannot yet.
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessNavigationPushTests {
    private func renderer<V: View>(_ view: V) -> _HeadlessRenderer {
        _HeadlessNavigation.reset()
        let renderer = _HeadlessRenderer(rootView: AnyView(view), width: 390, height: 844, scale: 1)
        renderer.enableAccessibility()
        _ = renderer.render()
        return renderer
    }

    /// Every label read on screen, in reading order.
    private func labels(_ renderer: _HeadlessRenderer) -> [String] {
        _ = renderer.render()
        return renderer.accessibilityNodes().compactMap(\.label).filter { !$0.isEmpty }
    }

    private func press(_ label: String, in renderer: _HeadlessRenderer) {
        guard let id = renderer.accessibilityNodes().first(where: { $0.label == label && $0.actionable })?.id else {
            Issue.record("no \(label) to press in \(labels(renderer))")
            return
        }
        #expect(renderer.performAccessibilityAction(on: id))
        _ = renderer.renderFrame(after: 0.5)
    }

    @Test
    func aLinkPushesItsDestinationInPlaceOfTheRoot() {
        let r = renderer(Home())
        #expect(labels(r).contains("Open"))
        press("Open", in: r)
        let shown = labels(r)
        #expect(shown.contains("Details"))
        #expect(!shown.contains("Open"))
    }

    @Test(arguments: [("One", "First"), ("Two", "Second"), ("Three", "Third"), ("Four", "Fourth")])
    func aLinkWithATagPushesItsOwnDestinationAndIsUnchosenWhenPopped(link: String, pushed: String) {
        let r = renderer(Tagged())
        press(link, in: r)
        #expect(labels(r).contains(pushed))
        #expect(_HeadlessNavigation.back())
        _ = r.renderFrame(after: 0.5)
        #expect(labels(r).contains("None"))
        #expect(!labels(r).contains(pushed))
    }

    @Test
    func aBarButtonPushesThroughALinkWithNoLabel() {
        let r = renderer(FromTheBar())
        press("Go", in: r)
        #expect(labels(r).contains("Pushed"))
    }

    /// State read only through an optional binding still updates the view that read it.
    @Test
    func aTabChosenFromCodeIsShown() {
        let r = renderer(Tabs())
        press("Go", in: r)
        #expect(labels(r).contains("Second") && !labels(r).contains("First"))
    }

    @Test
    func aPushedViewDismissedIsPoppedAndTheRootKeepsItsState() {
        let r = renderer(Home())
        press("Add", in: r)
        #expect(labels(r).contains("Count 1"))
        press("Open", in: r)
        press("Close", in: r)
        let shown = labels(r)
        #expect(!shown.contains("Details"))
        #expect(shown.contains("Count 1"))
    }

    @Test
    func aPushedViewsBarLeadsWithABackButtonThatPops() {
        let r = renderer(NavigationStack {
            NavigationLink("Open") { Text("Details") }
                .navigationTitle("Dogs")
        })
        press("Open", in: r)
        // The back button reads the title of the level under it.
        #expect(labels(r).contains { $0.contains("Dogs") })
        #expect(!labels(r).contains("Open"))
        press(labels(r).first { $0.contains("Dogs") } ?? "Dogs", in: r)
        #expect(labels(r).contains("Open"))
    }

    @Test
    func theSystemBackPopsTheLastPush() {
        let r = renderer(Home())
        #expect(!_HeadlessNavigation.back())
        press("Open", in: r)
        #expect(_HeadlessNavigation.back())
        _ = r.renderFrame(after: 0.5)
        #expect(labels(r).contains("Open"))
        #expect(!_HeadlessNavigation.back())
    }

    /// The oracle's push (motu's NavigationMotionProbe, capture 50736231446): the pushed level's
    /// and the covered level's progress, 33, 67, 100, 150, 200 and 300 ms after the slide starts.
    static let oraclePush: [(time: Double, progress: CGFloat)] = [
        (0.033, 0.128), (0.067, 0.351), (0.1, 0.543), (0.15, 0.76), (0.2, 0.88), (0.3, 0.979),
    ]

    /// The oracle's pop (capture 50736231446): the popped level's and the uncovered level's progress.
    static let oraclePop: [(time: Double, progress: CGFloat)] = [
        (0.033, 0.131), (0.067, 0.347), (0.1, 0.571), (0.15, 0.774), (0.2, 0.88), (0.3, 0.974),
    ]

    @Test
    func aPopSlidesOutAsTheOraclesDoesAndUncoversTheLevelUnder() throws {
        let r = renderer(NavigationStack {
            VStack(alignment: .leading) {
                Text("Root").frame(maxWidth: .infinity, alignment: .leading)
                NavigationLink("Open") { Text("Details").frame(maxWidth: .infinity, alignment: .leading) }
            }
        })
        func x(_ text: String) -> CGFloat? { r.renderFrame(after: 0).items.first { $0.text == text }?.frame[0] }
        let rootRest = try #require(x("Root"))
        let id = try #require(r.accessibilityNodes().first { $0.label == "Open" && $0.actionable }?.id)
        #expect(r.performAccessibilityAction(on: id))
        for _ in 0 ..< 90 { _ = r.renderFrame(after: 0.016) }
        let covered = try #require(x("Root"))
        #expect(abs(covered - (rootRest - 0.3 * 390)) < 0.5)
        #expect(_HeadlessNavigation.back())
        var began = r.currentTime
        while x("Root") == covered, r.currentTime < 3 {
            began = r.currentTime
            _ = r.renderFrame(after: 0.004)
        }
        for (time, progress) in Self.oraclePop {
            _ = r.renderFrame(after: began + time - r.currentTime)
            let root = try #require(x("Root"))
            let uncovered = (root - covered) / (rootRest - covered)
            #expect(abs(uncovered - progress) < 0.03, "uncovered at \(time) s: \(uncovered), the oracle's \(progress)")
            // The popped level is drawn until it has slid out.
            let details = try #require(x("Details"), "popped level gone at \(time) s")
            #expect(abs(details / 390 - progress) < 0.03, "popped at \(time) s: \(details / 390), the oracle's \(progress)")
        }
        for _ in 0 ..< 60 { _ = r.renderFrame(after: 0.016) }
        #expect(x("Root") == rootRest)
        #expect(x("Details") == nil)
    }

    @Test
    func aPushSlidesInAsTheOraclesDoesAndShiftsTheLevelItCovers() throws {
        let r = renderer(NavigationStack {
            VStack(alignment: .leading) {
                Text("Root").frame(maxWidth: .infinity, alignment: .leading)
                NavigationLink("Open") { Text("Details").frame(maxWidth: .infinity, alignment: .leading) }
            }
        })
        let id = try #require(r.accessibilityNodes().first { $0.label == "Open" && $0.actionable }?.id)
        func x(_ text: String) -> CGFloat? { r.renderFrame(after: 0).items.first { $0.text == text }?.frame[0] }
        let rootRest = try #require(x("Root"))
        #expect(r.performAccessibilityAction(on: id))
        // The frame the push is committed in: the slide starts from it.
        let start = try #require(x("Details"))
        // The slide begins on a frame after the push's commit (the last one still at the edge):
        // the oracle's times count from it.
        var began = r.currentTime
        while x("Details") == start, r.currentTime < 1 {
            began = r.currentTime
            _ = r.renderFrame(after: 0.004)
        }
        for (time, progress) in Self.oraclePush {
            _ = r.renderFrame(after: began + time - r.currentTime)
            // The level it covers dims as much: black at 10 % times the progress.
            let dim = r.renderFrame(after: 0).items.first { $0.color.map { $0.red == 0 && $0.green == 0 && $0.blue == 0 } ?? false && $0.frame[2] >= 389 }
            let dimmed = dim.map { CGFloat($0.opacity) * CGFloat($0.color?.alpha ?? 1) } ?? 0
            #expect(abs(dimmed - 0.1 * progress) < 0.004, "dimmed at \(time) s: \(dimmed), the oracle's \(0.1 * progress)")
            let pushed = try #require(x("Details"))
            let root = try #require(x("Root"))
            let shown = (start - pushed) / start
            let shifted = (rootRest - root) / (0.3 * 390)
            #expect(abs(shown - progress) < 0.03, "pushed at \(time) s: \(shown), the oracle's \(progress)")
            #expect(abs(shifted - progress) < 0.03, "covered at \(time) s: \(shifted), the oracle's \(progress)")
        }
        for _ in 0 ..< 60 { _ = r.renderFrame(after: 0.016) }
        // At rest nothing dims.
        #expect(!r.renderFrame(after: 0).items.contains { $0.color.map { $0.red == 0 && $0.green == 0 && $0.blue == 0 && $0.alpha < 0.5 } ?? false })
        #expect(x("Details") == 0)
        #expect(abs((try #require(x("Root"))) - (rootRest - 0.3 * 390)) < 0.5)
        #expect(start >= 389)
    }

    /// The oracle's bar as a level is pushed: it stays where it is; the pushed level's inline title fades
    /// in and slides from its leading edge at the trailing margin, the root's large title fades out, over
    /// 0.35 s on the curve (0.25, 0.1, 0.25, 1) (motu's NavigationMotionProbe, captures 50736231446 and
    /// 50921653622: the bar's layers' animations; the inline title from +206.67 points on 402).
    @Test
    func aPushCrossFadesTheBarAsTheOraclesDoes() throws {
        let r = renderer(NavigationStack {
            Text("Body").navigationTitle("Root")
                .toolbar { ToolbarItem { NavigationLink("Open") { Text("Details").navigationTitle("Level").navigationBarTitleDisplayMode(.inline) } } }
        })
        func item(_ text: String) -> _HeadlessSnapshot.Item? { r.renderFrame(after: 0).items.first { $0.text == text } }
        let rootTitle = try #require(item("Root"))
        let id = try #require(r.accessibilityNodes().first { $0.label == "Open" && $0.actionable }?.id)
        #expect(r.performAccessibilityAction(on: id))
        // The slide begins on a frame after the push's commit: the bar's times count from it.
        let start = try #require(item("Details")).frame[0]
        var began = r.currentTime
        while item("Details")?.frame[0] == start, r.currentTime < 1 {
            began = r.currentTime
            _ = r.renderFrame(after: 0.004)
        }
        let curve = UnitCurve.bezier(startControlPoint: UnitPoint(x: 0.25, y: 0.1), endControlPoint: UnitPoint(x: 0.25, y: 1))
        var restX: CGFloat?
        for time in [0.05, 0.1, 0.15, 0.2, 0.25, 0.3] {
            _ = r.renderFrame(after: began + time - r.currentTime)
            let shown = CGFloat(curve.value(at: time / 0.35))
            let level = try #require(item("Level"), "the pushed title at \(time) s")
            #expect(abs(CGFloat(level.opacity) - shown) < 0.04, "pushed title at \(time) s: \(level.opacity), the oracle's \(shown)")
            // Where it rests: its leading edge at the middle less half its width.
            let rest = (390 - level.frame[2]) / 2
            restX = rest
            // How much of its way in it still has to go, as the other motions here are compared: within
            // 0.03 (the start is found to 4 ms, the title then moving 500 points a second).
            let distance = 390 / 2 - 16 + level.frame[2] / 2
            let away = (level.frame[0] - rest) / distance
            #expect(abs(away - (1 - shown)) < 0.03, "pushed title at \(time) s: \(away) of its way away, the oracle's \(1 - shown)")
            // The root's large title fades where it is, though its level moves.
            if let root = item("Root") {
                #expect(abs(CGFloat(root.opacity) - (1 - shown)) < 0.04, "root title at \(time) s: \(root.opacity), the oracle's \(1 - shown)")
                #expect(abs(root.frame[0] - rootTitle.frame[0]) < 0.5, "root title moved to \(root.frame[0])")
            }
        }
        for _ in 0 ..< 60 { _ = r.renderFrame(after: 0.016) }
        let level = try #require(item("Level"))
        #expect(level.opacity == 1)
        #expect(abs(level.frame[0] - (restX ?? 0)) < 0.5)
    }

    /// A finger from the screen's leading edge to `to`, slowly (no fling), lifted or not.
    private func edgeSwipe(_ r: _HeadlessRenderer, to: CGFloat, lift: Bool = true) {
        r.touch(.began, id: 7, at: CGPoint(x: 2, y: 420))
        for step in 1 ... 20 {
            _ = r.renderFrame(after: 0.05)
            r.touch(.moved, id: 7, at: CGPoint(x: 2 + (to - 2) * CGFloat(step) / 20, y: 420))
        }
        _ = r.renderFrame(after: 0.05)
        if lift {
            r.touch(.ended, id: 7, at: CGPoint(x: to, y: 420))
            _ = r.renderFrame(after: 0.016)
        }
    }

    /// XCTest's finger from the leading edge to `to` at `speed` points a second, sampled 60 times a second,
    /// lifted as it arrives.
    private func flick(_ r: _HeadlessRenderer, to: CGFloat, speed: CGFloat) {
        r.touch(.began, id: 7, at: CGPoint(x: 0, y: 420))
        _ = r.renderFrame(after: 0.05)
        var x: CGFloat = 0
        while x < to {
            let next = min(x + speed / 60, to)
            _ = r.renderFrame(after: Double((next - x) / speed))
            x = next
            r.touch(.moved, id: 7, at: CGPoint(x: x, y: 420))
        }
        r.touch(.ended, id: 7, at: CGPoint(x: to, y: 420))
    }

    private func pushedStack(width: CGFloat = 390) throws -> (_HeadlessRenderer, (String) -> CGFloat?, CGFloat) {
        _HeadlessNavigation.reset()
        let r = _HeadlessRenderer(
            rootView: AnyView(NavigationStack {
                VStack(alignment: .leading) {
                    Text("Root").frame(maxWidth: .infinity, alignment: .leading)
                    NavigationLink("Open") { Text("Details").frame(maxWidth: .infinity, alignment: .leading) }
                }
            }),
            width: width, height: 844, scale: 1, touches: true
        )
        r.enableAccessibility()
        _ = r.render()
        func x(_ text: String) -> CGFloat? { r.renderFrame(after: 0).items.first { $0.text == text }?.frame[0] }
        let rootRest = try #require(x("Root"))
        let id = try #require(r.accessibilityNodes().first { $0.label == "Open" && $0.actionable }?.id)
        #expect(r.performAccessibilityAction(on: id))
        for _ in 0 ..< 90 { _ = r.renderFrame(after: 0.016) }
        return (r, x, rootRest)
    }

    @Test
    func aSwipeFromTheLeadingEdgeMovesTheLevelWithTheFingerAndPopsItPastTheMiddle() throws {
        let (r, x, rootRest) = try pushedStack()
        #expect(x("Details") == 0)
        edgeSwipe(r, to: 120, lift: false)
        // The level with the finger, from where the swipe began (its first event 15 points or more along:
        // 17.7 at this pace), and the one under it uncovered as much.
        let moved = try #require(x("Details"))
        #expect(abs(moved - (118 - 17.7)) < 1, "the level at \(moved)")
        let root = try #require(x("Root"))
        #expect(abs(root - (rootRest - 0.3 * 390 * (1 - moved / 390))) < 1, "the level under at \(root)")
        r.touch(.moved, id: 7, at: CGPoint(x: 260, y: 420))
        _ = r.renderFrame(after: 0.3)
        r.touch(.ended, id: 7, at: CGPoint(x: 260, y: 420))
        for _ in 0 ..< 90 { _ = r.renderFrame(after: 0.016) }
        #expect(x("Details") == nil)
        #expect(x("Root") == rootRest)
        #expect(!_HeadlessNavigation.back())
    }

    /// The oracle's swipe release: the pushed level's progress from where the finger left it (303.3 of
    /// 402) to the trailing edge, at each sampled frame, seconds from the fitted start of its motion
    /// (motu's BackSwipeProbe, XCTest's finger lifted at 0.81 of the width, capture 50898057112).
    static let oracleRelease: [(TimeInterval, CGFloat)] = [
        (0.0347, 0.515), (0.0513, 0.722), (0.0680, 0.849), (0.0847, 0.922), (0.1013, 0.962), (0.1180, 0.982),
    ]

    @Test
    func aSwipeLiftedPastTheMiddleFinishesAsTheOraclesDoes() throws {
        let (r, x, rootRest) = try pushedStack()
        // The oracle's finger: 0.81 of the width, at 800 points a second.
        flick(r, to: 316, speed: 800)
        let left = try #require(x("Details"))
        var began = r.currentTime
        while x("Details") == left, r.currentTime < 3 {
            began = r.currentTime
            _ = r.renderFrame(after: 0.004)
        }
        for (time, progress) in Self.oracleRelease {
            _ = r.renderFrame(after: began + time - r.currentTime)
            let pushed = try #require(x("Details"), "popped level gone at \(time) s")
            let done = (pushed - left) / (390 - left)
            #expect(abs(done - progress) < 0.03, "released at \(time) s: \(done), the oracle's \(progress)")
            // The level under it follows, 30 % as far (the oracle's root marker within 0.1 pt of that).
            let root = try #require(x("Root"))
            #expect(abs(root - (rootRest - 0.3 * (390 - pushed))) < 1, "the level under at \(root)")
        }
        for _ in 0 ..< 30 { _ = r.renderFrame(after: 0.016) }
        #expect(x("Details") == nil)
        #expect(x("Root") == rootRest)
    }

    /// The oracle's swipe lifted before the middle: how much of the way back the pushed level has gone
    /// (from 104 of 402 points to 0), at each sampled frame, seconds from the fitted start of its motion
    /// (motu's BackSwipeProbe, XCTest's finger lifted slowly at 0.26 of the width, capture 50921653622).
    static let oracleGoBack: [(TimeInterval, CGFloat)] = [
        (0.0308, 0.193), (0.0474, 0.369), (0.0641, 0.515), (0.0808, 0.627), (0.0974, 0.734), (0.1141, 0.806),
        (0.1308, 0.863), (0.1474, 0.901), (0.1641, 0.931), (0.1808, 0.953),
    ]

    @Test
    func aSwipeLiftedBeforeTheMiddleGoesBackAsTheOraclesDoes() throws {
        let (r, x, rootRest) = try pushedStack()
        edgeSwipe(r, to: 104, lift: false)
        let left = try #require(x("Details"))
        r.touch(.ended, id: 7, at: CGPoint(x: 104, y: 420))
        var began = r.currentTime
        while x("Details") == left, r.currentTime < 3 {
            began = r.currentTime
            _ = r.renderFrame(after: 0.004)
        }
        for (time, progress) in Self.oracleGoBack {
            _ = r.renderFrame(after: began + time - r.currentTime)
            let pushed = try #require(x("Details"))
            let back = (left - pushed) / left
            #expect(abs(back - progress) < 0.03, "back at \(time) s: \(back), the oracle's \(progress)")
            let root = try #require(x("Root"))
            #expect(abs(root - (rootRest - 0.3 * (390 - pushed))) < 1, "the level under at \(root)")
        }
        for _ in 0 ..< 60 { _ = r.renderFrame(after: 0.016) }
        #expect(x("Details") == 0)
        #expect(_HeadlessNavigation.back())
    }

    /// The oracle's swipes (motu's BackSwipeProbe, XCTest's finger on a 402-point window, capture
    /// 50951040719): where the finger lifted, how fast it went, whether the level popped, and the response
    /// its samples fit (nil: a flick's, whose frames were dropped or whose response this does not match), and how far behind the finger its
    /// level was (nil: sampled between two of the finger's events).
    static let oracleSwipes: [(to: CGFloat, speed: CGFloat, pops: Bool, response: Double?, trail: CGFloat?)] = [
        (120, 200, false, 0.240, 16), (330, 800, true, 0.124, 26.7), (169, 150, false, 0.238, 15),
        (189, 150, false, 0.238, 15), (205, 150, true, 0.238, 15.3), (221, 150, true, 0.236, nil),
        (241, 150, true, 0.240, 14.3), (80, 300, false, 0.196, nil), (80, 600, true, 0.234, nil),
        (80, 1000, true, nil, nil), (80, 1500, true, nil, nil),
    ]

    @Test(arguments: oracleSwipes.indices)
    func aSwipePopsAndSettlesAsTheOraclesDoes(index: Int) throws {
        let (to, speed, pops, response, trail) = Self.oracleSwipes[index]
        let (r, x, _) = try pushedStack(width: 402)
        flick(r, to: to, speed: speed)
        let left = try #require(x("Details"))
        // The level trails the finger by where it was when the swipe began: 15 to 16 points behind the
        // oracle's slow fingers, 27 behind the one at 800 points a second.
        if let trail { #expect(abs(to - left - trail) < 2, "the level \(to - left) behind, the oracle's \(trail)") }
        let edge: CGFloat = pops ? 402 : 0
        func done() -> Double? { x("Details").map { Double(($0 - left) / (edge - left)) } }
        if let response {
            while done() == 0, r.currentTime < 8 { _ = r.renderFrame(after: 0.002) }
            // How long the spring takes from here to 90 % of the way, on the oracle's response.
            let omega = 2 * Double.pi / response
            func when(_ p: Double) -> Double {
                var low = 0.0, high = 2.0
                for _ in 0 ..< 60 {
                    let t = (low + high) / 2
                    if 1 - (1 + omega * t) * exp(-omega * t) < p { low = t } else { high = t }
                }
                return low
            }
            let first = try #require(done())
            let began = r.currentTime - when(first)
            for p in [0.3, 0.5, 0.7, 0.9] where p > first {
                _ = r.renderFrame(after: began + when(p) - r.currentTime)
                let at = try #require(done(), "gone at \(p)")
                // Lifted at 300 points a second the oracle's level had 62 points to go back, from a swipe begun
                // at 19 of the finger's points, not 15: 3 points less than here, so a little quicker.
                #expect(abs(at - p) < (speed == 300 ? 0.06 : 0.05), "lifted at \(to), \(speed) pt/s: \(at) of the way, the oracle's \(p)")
            }
        }
        for _ in 0 ..< 60 { _ = r.renderFrame(after: 0.016) }
        #expect((x("Details") == nil) == pops, "lifted at \(to), \(speed) pt/s")
    }

    @Test
    func aSwipeLiftedBeforeTheMiddleGoesBack() throws {
        let (r, x, rootRest) = try pushedStack()
        edgeSwipe(r, to: 120)
        for _ in 0 ..< 90 { _ = r.renderFrame(after: 0.016) }
        #expect(x("Details") == 0)
        #expect(abs((try #require(x("Root"))) - (rootRest - 0.3 * 390)) < 0.5)
        #expect(_HeadlessNavigation.back())
    }

    @Test
    func aLinkActiveWhenItAppearsShowsItsDestinationPushed() throws {
        let r = renderer(Bound())
        let shown = labels(r)
        #expect(shown.contains("Pushed"))
        #expect(shown.contains("Root"))  // the back button's title: the level under it
        #expect(!shown.contains("Active"))  // hidden under the pushed level
        #expect(_HeadlessNavigation.back())
        let after = labels(r)
        #expect(after.contains("Inactive"))  // popping cleared the binding
        #expect(!after.contains("Pushed"))
        let id = try #require(r.accessibilityNodes().first { $0.label == "Open" && $0.actionable }?.id)
        #expect(r.performAccessibilityAction(on: id))
        let again = labels(r)
        #expect(again.contains("Pushed"))
    }
}
#endif