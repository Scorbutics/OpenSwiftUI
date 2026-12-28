//
//  HeadlessReadOnceTests.swift
//  OpenSwiftUITests

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) import OpenSwiftUI
import Testing

private final class Source: ObservableObject {
    @Published var changes = 0
    /// Not published: shown by the next change that is.
    var name = "none"
    init() { DispatchQueue.main.async { [weak self] in self?.changes += 1 } }
}

private struct Late: View {
    @StateObject private var source = Source()
    var body: some View { Text("From \(source.name)").onAppear { source.name = "the app" } }
}

private struct Tabs: View {
    var body: some View {
        TabView {
            Text("First").tabItem { Text("One") }
            Late().tabItem { Text("Two") }
        }
    }
}

@MainActor private var read: [String] = []

/// A page that says when its body is read.
private struct Told<Content: View>: View {
    let name: String
    @ViewBuilder let content: Content
    var body: some View {
        let _ = read.append(name)
        content
    }
}

private struct ManyTabs: View {
    var body: some View {
        TabView {
            Told(name: "first") { Text("First") }.tabItem { Text("One") }
            Told(name: "text") { Text("a") }.tabItem { Text("Two") }
            Told(name: "stack") { NavigationStack { Text("a") } }.tag(3).tabItem { Text("Three") }
            Told(name: "view") { NavigationView { Text("a") } }.tabItem { Text("Four") }
            Told(name: "list") { List { Text("a") } }.tabItem { Text("Five") }
        }
    }
}

private struct FewTabs: View {
    var body: some View {
        TabView {
            Told(name: "first") { Text("First") }.tabItem { Text("One") }
            Told(name: "scroll") { ScrollView { Text("a") } }.tabItem { Text("Two") }
            Told(name: "form") { Form { Text("a") } }.tabItem { Text("Three") }
        }
    }
}

private final class Counter: ObservableObject {
    private(set) var count = 0
    func next() -> Int? { guard count < 40 else { return nil }; count += 1; return count }
}

/// Every reading of a cell takes the next number, as grid-compositional-layout's IndexManager gives the next picture.
private struct Numbered: View {
    @StateObject private var counter = Counter()

    private var cell: AnyView {
        guard let n = counter.next() else { return AnyView(EmptyView()) }
        return AnyView(Text("cell \(n)").frame(height: 40))
    }

    var body: some View {
        ScrollView {
            ForEach(0 ..< 2) { _ in
                ForEach(0 ..< 2) { row in
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: row + 2)) { ForEach(0 ..< row + 2) { _ in cell } }
                }
            }
            .padding(.all, 16)
        }
        .navigationTitle("Numbered")
    }
}

@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessReadOnceTests {
    private func labels(_ r: _HeadlessRenderer) -> [String] { r.accessibilityNodes().compactMap(\.label) }

    @Test
    func aChangePublishedAfterAPageAppearsShowsWhatItsAppearingSet() async throws {
        let r = _HeadlessRenderer(rootView: AnyView(Tabs()), width: 300, height: 500, scale: 1)
        r.enableAccessibility()
        _ = r.render()
        let two = try #require(r.accessibilityNodes().first { $0.label == "Two" }?.id)
        #expect(r.performAccessibilityAction(on: two))
        for _ in 0 ..< 10 { _ = r.renderFrame(after: 0.016); try await Task.sleep(nanoseconds: 5_000_000) }
        #expect(labels(r).contains("From the app"), "\(labels(r))")
    }

    /// iOS makes a tab's page when it is first shown: what it does as it is made is done then (motu's recording of MyCardBook,
    /// ios-apps run 52254263390, whose credits are read as their tab appears).
    @Test(arguments: [0, 1])
    func aTabNotShownIsNotRead(tabs: Int) {
        read = []
        let r = _HeadlessRenderer(rootView: tabs == 0 ? AnyView(ManyTabs()) : AnyView(FewTabs()), width: 400, height: 700, scale: 1)
        _ = r.render()
        #expect(Set(read) == ["first"])
    }

    /// iOS reads what is in a lazy grid's cell twice, so an app that counts the readings shows every other one; a grid is as
    /// high as its rows, eight points from the next (motu's recording of grid-compositional-layout, ios-apps run 52254263390).
    @Test
    func aLazyGridsCellIsReadTwice() async throws {
        let r = _HeadlessRenderer(rootView: AnyView(NavigationView { NavigationLink("Go") { Numbered() } }.navigationViewStyle(.stack)), width: 300, height: 700, scale: 1)
        r.enableAccessibility()
        _ = r.render()
        let go = try #require(r.accessibilityNodes().first { $0.label == "Go" }?.id)
        #expect(r.performAccessibilityAction(on: go))
        for _ in 0 ..< 40 { _ = r.renderFrame(after: 0.016) }
        _ = r.render()
        let cells = r.accessibilityNodes().filter { $0.label?.hasPrefix("cell") == true }
        #expect(cells.compactMap(\.label) == (1 ... 10).map { "cell \($0 * 2)" })
        let tops = Set(cells.compactMap { $0.frame?[1] }).sorted()
        #expect(zip(tops, tops.dropFirst()).map { $1 - $0 } == [48, 48, 48], "\(cells.map(\.frame))")
    }
}
#endif
