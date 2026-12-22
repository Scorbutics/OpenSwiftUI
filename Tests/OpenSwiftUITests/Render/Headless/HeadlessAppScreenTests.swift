//
//  HeadlessAppScreenTests.swift
//  OpenSwiftUITests
//
//  What real apps' screens needed once launched on Linux: links pushed by value and through a path,
//  links in lists, the list styles, tabs chosen by their items, and images that are files of the bundle.

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) import OpenSwiftUI
import Testing

private struct Fruit: Hashable { var name: String }

private final class Route: ObservableObject {
    @Published var path = NavigationPath()
    @Published var fruits: [Fruit] = []
    @Published var shown = false
}

private struct ByValue: View {
    var body: some View {
        NavigationStack {
            List {
                NavigationLink("Pear", value: Fruit(name: "Pear"))
                NavigationLink("Seven", value: 7)
            }
            .navigationDestination(for: Fruit.self) { Text("Fruit \($0.name)") }
            .navigationDestination(for: Int.self) { Text("Number \($0)") }
            .navigationTitle("Values")
        }
    }
}

private struct ByPath: View {
    @ObservedObject var route: Route

    var body: some View {
        NavigationStack(path: $route.path) {
            NavigationLink("Pear", value: Fruit(name: "Pear"))
                .navigationDestination(for: Fruit.self) { fruit in Text("Fruit \(fruit.name)").navigationTitle(fruit.name) }
                .navigationTitle("Root")
        }
    }
}

private struct ByFlag: View {
    @ObservedObject var route: Route

    var body: some View {
        NavigationStack {
            Text("Root")
                .navigationDestination(isPresented: $route.shown) { Text("Shown") }
        }
    }
}

private struct Tabs: View {
    var body: some View {
        TabView {
            Text("First screen").tabItem { VStack { Image(systemName: "house"); Text("One") } }
            Counting().tabItem { Label("Two", systemImage: "gear") }
        }
    }
}

private struct Counting: View {
    @State private var count = 0

    var body: some View {
        Button("Count \(count)") { count += 1 }
    }
}

// The headless host runs a whole view graph: OpenAttributeGraph cannot yet.
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessAppScreenTests {
    private func renderer<V: View>(_ view: V) -> _HeadlessRenderer {
        _HeadlessNavigation.reset()
        let renderer = _HeadlessRenderer(rootView: AnyView(view), width: 390, height: 844, scale: 1)
        renderer.enableAccessibility()
        _ = renderer.render()
        return renderer
    }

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
    func aValueLinkPushesWhatItsTypesDestinationShows() {
        let r = renderer(ByValue())
        press("Pear", in: r)
        #expect(labels(r).contains("Fruit Pear"))
        let other = renderer(ByValue())
        press("Seven", in: other)
        #expect(labels(other).contains("Number 7"))
    }

    @Test
    func aPathPushesAndPopsAndFollowsWhatIsPushed() {
        let route = Route()
        let r = renderer(ByPath(route: route))
        press("Pear", in: r)
        #expect(route.path.count == 1)
        #expect(labels(r).contains("Fruit Pear"))
        #expect(_HeadlessNavigation.back())
        _ = r.renderFrame(after: 0.5)
        #expect(route.path.isEmpty)
        #expect(!labels(r).contains("Fruit Pear"))
        route.path.append(Fruit(name: "Fig"))
        route.path.append(Fruit(name: "Kiwi"))
        #expect(labels(r).contains("Fruit Kiwi"))
        route.path.removeLast()
        #expect(labels(r).contains("Fruit Fig"))
        route.path = NavigationPath()
        #expect(labels(r).contains("Pear"))
    }

    @Test
    func aPathSetBeforeTheStackAppearsIsShown() {
        let route = Route()
        route.path.append(Fruit(name: "Plum"))
        #expect(labels(renderer(ByPath(route: route))).contains("Fruit Plum"))
    }

    @Test
    func aPresentedDestinationFollowsItsBinding() {
        let route = Route()
        let r = renderer(ByFlag(route: route))
        route.shown = true
        #expect(labels(r).contains("Shown"))
        #expect(_HeadlessNavigation.back())
        _ = r.renderFrame(after: 0.5)
        #expect(!route.shown)
        #expect(labels(r).contains("Root"))
    }

    @Test
    func aListsLinkIsInTheTextColour() throws {
        func colour<V: View>(_ view: V) throws -> _HeadlessSnapshot.RGBA {
            let item = try #require(renderer(NavigationStack { view }).render().items.first { $0.text == "Pear" })
            return try #require(item.glyphs?.first?.color)
        }
        let link = NavigationLink("Pear") { Text("Details") }
        let row = try colour(List { link })
        #expect(row.red == 0 && row.green == 0 && row.blue == 0)
        #expect(try colour(link).blue > 0.9)
    }

    @Test
    func aPlainListsRowsGoFromEdgeToEdge() throws {
        func row<S: ListStyle>(_ style: S) throws -> CGFloat {
            let items = renderer(List { Text("Row") }.listStyle(style)).render().items
            return try #require(items.first { $0.text == "Row" }).frame[0]
        }
        #expect(try row(.insetGrouped) == 32)
        #expect(try row(.plain) == 16)
        #expect(try row(.grouped) == 16)
    }

    @Test
    func aListsBackgroundGoesOnUnderTheBar() throws {
        let items = renderer(NavigationStack { List { Text("Row") }.navigationTitle("Title") }).render().items
        let background = try #require(items.first { $0.kind == .fill && ($0.color.map { abs($0.blue - 247.0 / 255) < 0.002 } ?? false) })
        #expect(background.frame[1] == 0 && background.frame[3] == 844)
    }

    @Test
    func aTabIsChosenByItsItemAndKeepsItsState() {
        let r = renderer(Tabs())
        #expect(labels(r).contains("First screen"))
        press("Two", in: r)
        #expect(!labels(r).contains("First screen"))
        press("Count 0", in: r)
        press("One", in: r)
        #expect(labels(r).contains("First screen"))
        press("Two", in: r)
        #expect(labels(r).contains("Count 1"))
    }

    @Test
    func aStackedTabItemIsDrawnAsALabel() throws {
        let items = renderer(Tabs()).render().items
        let one = try #require(items.first { $0.text == "One" }), two = try #require(items.first { $0.text == "Two" })
        #expect(one.frame[1] == two.frame[1] && one.frame[3] == two.frame[3])
    }

    @Test
    func anImageCanBeAFileByItsPath() throws {
        var png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 13, 0x49, 0x48, 0x44, 0x52])
        for v in [UInt32(60), 40] { withUnsafeBytes(of: v.bigEndian) { png.append(contentsOf: $0) } }
        png.append(contentsOf: [8, 6, 0, 0, 0, 0, 0, 0, 0])
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("loose-\(getpid())@2x.png")
        try png.write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let name = file.path.replacingOccurrences(of: "@2x.png", with: "")
        let image = try #require(renderer(Image(name, bundle: .main)).render().items.first { $0.kind == .image })
        #expect(image.frame[2] == 30 && image.frame[3] == 20)
    }

    @Test
    func aClippedCastersShadowIsNotCutByItsClip() throws {
        let view = Image(systemName: "xmark").hidden().overlay {
            Text("Cut").frame(width: 40, height: 40).clipShape(Circle()).shadow(color: .black, radius: 4)
        }
        let item = try #require(renderer(view).render().items.first { $0.shadow != nil })
        #expect(item.shadow?.clips?.count == 1)
        #expect((item.clips ?? []).isEmpty)
    }
}
#endif
