//
//  HeadlessThirteenthAppsTests.swift
//  OpenSwiftUITests
//
//  What a thirteenth batch of apps not seen before asked for, where the oracle's recording of them has it (motu's ios-apps
//  run 53117319492, and its own Thirteenths, 53131643053, on an iPhone 16 Pro).

#if !canImport(Darwin)
import Foundation
@_spi(Headless) @testable import OpenSwiftUI
import OpenAttributeGraphShims
@_spi(Headless) @testable import OpenSwiftUICore
import Testing

@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessThirteenthAppsTests {
    private func phone<V: View>(_ view: V) -> _HeadlessRenderer {
        _HeadlessNavigation.reset()
        let safeArea = EdgeInsets(top: 62, leading: 0, bottom: 34, trailing: 0)
        var environment = EnvironmentValues()
        environment._headlessWindow = _HeadlessWindow(
            size: CGSize(width: 402, height: 874), safeArea: safeArea, statusBarHeight: 56 + 1.0 / 3
        )
        let r = _HeadlessRenderer(
            rootView: AnyView(view.environment(\.horizontalSizeClass, .compact)), width: 402, height: 874, scale: 3, safeArea: safeArea, environment: environment, touches: true
        )
        r.enableAccessibility()
        _ = r.render()
        return r
    }

    private func settle(_ r: _HeadlessRenderer) { for _ in 0 ..< 12 { _ = r.renderFrame(after: 0.1) } }

    private func frame(_ label: String, _ r: _HeadlessRenderer) -> CGRect? {
        r.accessibilityNodes().last { $0.label == label }?.frame.map { CGRect(x: $0[0], y: $0[1], width: $0[2], height: $0[3]) }
    }

    private func tap(_ at: CGPoint, _ r: _HeadlessRenderer) {
        r.touch(.began, id: 1, at: at, time: r.currentTime)
        _ = r.renderFrame(after: 0.05)
        r.touch(.ended, id: 1, at: at, time: r.currentTime)
        settle(r)
    }

    private struct Named: View {
        var body: some View {
            TabView {
                Text("Page one").navigationTitle("One").toolbar { Button("Act one") {} }.tabItem { Label("First", systemImage: "house") }
                Text("Page two").navigationTitle("Two").toolbar { Button("Act two") {} }.tabItem { Label("Second", systemImage: "star") }
                Text("Page three").tabItem { Label("Third", systemImage: "heart") }
            }
        }
    }

    private func said(_ r: _HeadlessRenderer) -> [String] { r.accessibilityNodes().compactMap(\.label) }
    private func tap(_ label: String, _ r: _HeadlessRenderer) throws {
        let f = try #require(frame(label, r), "\(label) in \(said(r))")
        tap(CGPoint(x: f.midX, y: f.midY), r)
    }

    /// Tabs in one stack: the title is the one around them, and each tab visited adds its buttons.
    @Test func tabsInAStack() throws {
        let r = phone(NavigationStack { Named().navigationTitle("Outer") })
        #expect(said(r) == ["Page one", "First", "Second", "Third", "Act one", "Outer"], "\(said(r))")
        try tap("Second", r)
        #expect(said(r) == ["Page two", "First", "Second", "Third", "Act one", "Act two", "Outer"], "\(said(r))")
        // Each button beside the other, 8 apart.
        let first = try #require(frame("Act one", r)), second = try #require(frame("Act two", r))
        #expect(abs(second.minX - first.maxX - 8) < 0.5 && abs(second.maxX - 386) < 0.5, "\(first) \(second)")
        try tap("Third", r)
        #expect(said(r).first == "Page three")
        try tap("First", r)
        #expect(said(r).first == "Page one")
        let untitled = phone(NavigationStack { Named() })
        #expect(!said(untitled).contains("One"), "\(said(untitled))")
        #expect(abs((frame("Page one", untitled)?.minY ?? 0) - 435.5) < 1.5, "\(String(describing: frame("Page one", untitled)))")
    }

    /// A page larger than the tabs is in the middle of what the bars leave, and moves no other.
    @Test func aPageLargerThanTheTabs() throws {
        let r = phone(TabView {
            Text("Plain").tabItem { Label("First", systemImage: "house") }
            NavigationView { Form { Section("In it") { Text("Row") } }.frame(width: 400, height: 700) }.frame(width: 800, height: 800)
                .tabItem { Label("Second", systemImage: "star") }
        })
        let plain = frame("Plain", r)
        try tap("Second", r)
        #expect(abs((frame("Row", r)?.minY ?? 0) - 115.3) < 1.5, "\(String(describing: frame("Row", r)))")
        try tap("First", r)
        #expect(frame("Plain", r) == plain)
    }

    /// What scrolls across is under the status bar where it ignores the safe area (Sismanoglou's gallery).
    @Test func sidewaysWithoutTheSafeArea() {
        let r = phone(ScrollView(.horizontal) {
            HStack { Color.green.frame(width: 300); Text("End") }.ignoresSafeArea()
        })
        #expect(abs((frame("End", r)?.minY ?? 0) - 426.8) < 1.5, "\(String(describing: frame("End", r)))")
    }

    /// Shaadify: the innermost title is the one shown.
    @Test func theInnermostTitleShows() {
        let r = phone(NavigationStack { Text("Page").navigationTitle("Inner").navigationBarTitle("Outer") })
        #expect(said(r).contains("Inner") && !said(r).contains("Outer"), "\(said(r))")
    }
}
#endif
