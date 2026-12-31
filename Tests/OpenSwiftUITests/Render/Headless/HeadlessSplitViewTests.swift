//
//  HeadlessSplitViewTests.swift
//  OpenSwiftUITests

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) @testable import OpenSwiftUI
import Testing

/// A split view on a phone (motu's recording of RoutingManager, run 52244870549).
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessSplitViewTests {
    private func renderer(_ view: some View, touches: Bool = false) -> _HeadlessRenderer {
        let renderer = _HeadlessRenderer(rootView: AnyView(view), width: 402, height: 874, touches: touches)
        settle(renderer)
        return renderer
    }

    private func settle(_ renderer: _HeadlessRenderer) {
        for _ in 0 ..< 60 { _ = renderer.renderFrame(after: 0.03) }
    }

    private func texts(_ renderer: _HeadlessRenderer) -> [String] { renderer.renderFrame(after: 0).items.compactMap(\.text) }

    private func touch(_ text: String, in renderer: _HeadlessRenderer) throws {
        let item = try #require(renderer.renderFrame(after: 0).items.last { $0.text == text }, "no \(text) in \(texts(renderer))")
        let point = CGPoint(x: item.frame[0] + item.frame[2] / 2, y: item.frame[1] + item.frame[3] / 2)
        renderer.touch(.began, id: 1, at: point)
        _ = renderer.renderFrame(after: 0.05)
        renderer.touch(.ended, id: 1, at: point)
        settle(renderer)
    }

    private func back(_ renderer: _HeadlessRenderer) {
        #expect(_HeadlessNavigation.back())
        settle(renderer)
    }

    @Test
    func aValueLinkOfTheSidebarIsChosenAndShowsTheDetailUnderOneBar() throws {
        struct Mail: View {
            @State private var folder: String?
            @State private var path: [Int] = []
            var body: some View {
                NavigationSplitView {
                    List(["Inbox", "Archive"], id: \.self, selection: $folder) { NavigationLink($0, value: $0) }
                        .navigationTitle("Folders \(folder ?? "none")")
                } detail: {
                    NavigationStack(path: $path) {
                        NavigationLink("Letter", value: 1)
                            .navigationTitle(folder ?? "Nothing")
                            .navigationDestination(for: Int.self) { Text("Letter \($0)") }
                    }
                }
            }
        }
        let r = renderer(Mail(), touches: true)
        #expect(texts(r).contains("Folders none"))
        try touch("Inbox", in: r)
        // One bar: the detail's title under the way back.
        #expect(texts(r).contains("Letter"))
        #expect(texts(r).filter { $0 == "Folders Inbox" }.count == 1)
        try touch("Letter", in: r)
        #expect(texts(r).contains("Letter 1"))
        back(r)
        back(r)
        #expect(texts(r).contains("Folders none"))
        try touch("Archive", in: r)
        #expect(texts(r).contains("Letter"))
    }

    @Test
    func aRowChosenInEachColumnShowsTheNext() throws {
        struct Columns: View {
            @State private var first: Int?
            @State private var second: String?
            var body: some View {
                NavigationSplitView {
                    List(1 ..< 4, id: \.self, selection: $first) { Text("First \($0)") }
                } content: {
                    List(["a", "b"], id: \.self, selection: $second) { Text("Second \($0) of \(first ?? 0)") }
                } detail: {
                    Text("Detail \(first ?? 0) \(second ?? "none")")
                }
            }
        }
        let r = renderer(Columns(), touches: true)
        try touch("First 2", in: r)
        #expect(texts(r).contains("Second b of 2"))
        try touch("Second b of 2", in: r)
        #expect(texts(r).contains("Detail 2 b"))
    }

    /// ActionHub (motu's ios-apps run 52976059018): made and chosen from the empty page, the first one is shown.
    @Test
    func aRowChosenAsTheListComesShowsTheNext() throws {
        struct Hub: View {
            @State private var made: [Int] = []
            @State private var chosen: Int?
            var body: some View {
                NavigationSplitView {
                    Group {
                        if made.isEmpty {
                            ContentUnavailableView { Text("None yet") } actions: {
                                Button("Make one") { withAnimation { made = [7]; chosen = 7 } }
                            }
                        } else {
                            List(selection: $chosen) { ForEach(made, id: \.self) { Text("Number \($0)").tag($0 as Int?) } }
                        }
                    }
                    .navigationTitle("Hub")
                } detail: {
                    if let chosen { Text("Detail \(chosen)") } else { Text("Nothing chosen") }
                }
            }
        }
        let r = renderer(Hub(), touches: true)
        try touch("Make one", in: r)
        #expect(texts(r).contains("Detail 7"))
        back(r)
        #expect(texts(r).contains("Number 7"))
    }

    /// motu's recording of Voyager (run 52244870549).
    @Test
    func aURLOfTheAppsOwnSchemeIsGivenBackToIt() {
        struct Page: View {
            @State private var shown = "nothing"
            var body: some View { Text("Shown \(shown)").onOpenURL { shown = $0.host ?? "none" } }
        }
        let r = renderer(Page())
        #expect(!HeadlessOwnURLs.open(URL(string: "https://detail")!, schemes: ["voyager"]))
        #expect(HeadlessOwnURLs.open(URL(string: "voyager://detail")!, schemes: ["voyager"]))
        settle(r)
        #expect(texts(r).contains("Shown detail"))
    }
}
#endif
