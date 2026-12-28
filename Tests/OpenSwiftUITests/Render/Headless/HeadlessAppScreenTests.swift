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

/// Two views of one user default: one writes what the other shows.
private struct Stored: View {
    static let key = "HeadlessAppScreenTests.count"

    struct Writes: View {
        @AppStorage(Stored.key) var count = 0
        var body: some View { Button("Add") { count += 1 } }
    }

    struct Reads: View {
        @AppStorage(Stored.key) var count = 0
        var body: some View { Text("Stored \(count)") }
    }

    var body: some View { VStack { Writes(); Reads() } }
}

/// An object whose only property is a stored one, and another that has the same.
private struct Settings: View {
    final class Model: ObservableObject { @AppStorage(Stored.key) var count = 0 }

    @StateObject private var one = Model()
    @StateObject private var other = Model()

    var body: some View {
        VStack {
            Button("Add") { one.count += 1 }
            Shown(model: one)
            Shown(model: other)
            Toggle("More", isOn: Binding(get: { other.count > 0 }, set: { other.count = $0 ? 5 : 0 }))
        }
    }

    struct Shown: View {
        @ObservedObject var model: Model
        var body: some View { Text("Kept \(model.count)") }
    }
}

private struct OwnBar: View {
    @ObservedObject var route: Route

    var body: some View {
        TabView {
            Text("Screen").toolbar(route.shown ? .visible : .hidden, for: .tabBar).tabItem { Text("One") }
        }
    }
}

// The headless host runs a whole view graph: OpenAttributeGraph cannot yet.
private struct Sheeted: View {
    @State private var isShown = true
    var disabled: Bool

    var body: some View {
        Text("Under").sheet(isPresented: $isShown) { Text("Sheet").interactiveDismissDisabled(disabled) }
    }
}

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

    /// A list as wide as the oracle's screen (motu's ListStyleProbe, capture 51113133664): what it draws,
    /// by its text, and its separators.
    private func wideList<S: ListStyle>(_ style: S) -> (text: (String) -> CGRect?, lines: [CGRect], colour: (String) -> _HeadlessSnapshot.RGBA?) {
        let list = List {
            Section {
                Text("One")
                Button("Press") {}
            } header: { Text("Head") } footer: { Text("Foot") }
            Section { Text("Two") }
        }.listStyle(style)
        let renderer = _HeadlessRenderer(rootView: AnyView(list), width: 402, height: 874, scale: 3)
        let items = renderer.render().items
        func rect(_ i: _HeadlessSnapshot.Item) -> CGRect { CGRect(x: i.frame[0], y: i.frame[1], width: i.frame[2], height: i.frame[3]) }
        return (
            { text in items.first { $0.text?.lowercased() == text.lowercased() }.map(rect) },
            items.filter { $0.kind == .fill && $0.frame[3] < 0.5 && $0.frame[3] > 0 }.map(rect),
            { text in items.first { $0.text == text }?.glyphs?.first?.color }
        )
    }

    @Test
    func aWideListsMarginsAreTwentyPoints() throws {
        #expect(try #require(wideList(.insetGrouped).text("One")).minX == 40)
        #expect(try #require(wideList(.plain).text("One")).minX == 20)
        #expect(try #require(wideList(.grouped).text("One")).minX == 20)
    }

    @Test
    func aPlainListsFooterIsARowAndItsSeparatorsReachTheEdge() throws {
        let list = wideList(.plain)
        let press = try #require(list.text("Press")), foot = try #require(list.text("Foot")), two = try #require(list.text("Two"))
        #expect(abs(foot.midY - press.midY - 44) < 0.5)
        #expect(abs(two.midY - foot.midY - 44) < 0.5)
        #expect(!list.lines.isEmpty && list.lines.allSatisfy { $0.minX == 20 && $0.maxX == 402 })
    }

    // MARK: What a fifth ten apps needed (ios-apps run 51857508525)

    private func items<V: View>(_ view: V) -> [_HeadlessSnapshot.Item] {
        _HeadlessRenderer(rootView: AnyView(view), width: 402, height: 874, scale: 3).render().items
    }

    /// rick-and-morty-app: "Select a character" is the second column's, which an iPhone does not show.
    @available(*, deprecated)
    @Test
    func aNavigationViewShowsTheFirstOfItsViews() {
        let texts = items(NavigationView { Text("List"); Text("Select") }).compactMap(\.text)
        #expect(texts.contains("List") && !texts.contains("Select"))
    }

    /// SwiftLift's home: a header, what is in the middle, a footer.
    @Test
    func aStacksRootOfSeveralViewsIsAColumn() throws {
        let shown = items(NavigationStack { Text("Top"); Spacer(); Text("Middle"); Spacer(); Text("Bottom") })
        let tops = try ["Top", "Middle", "Bottom"].map { name in try #require(shown.first { $0.text == name }).frame[1] }
        #expect(tops[0] < 100 && abs(tops[1] - 440) < 30 && tops[2] > 800)
    }

    /// SwiftLift's statistics: 15 asked for, 15 there.
    @Test
    func aListsSectionsAreAsFarApartAsAsked() throws {
        func gap(_ spacing: CGFloat?) throws -> CGFloat {
            let list = List { Section { Text("One") }; Section { Text("Two") } }
            let shown = spacing.map { items(list.listSectionSpacing($0)) } ?? items(list)
            let one = try #require(shown.first { $0.text == "One" }), two = try #require(shown.first { $0.text == "Two" })
            return two.frame[1] - one.frame[1]
        }
        #expect(abs(try gap(nil) - gap(15) - 20) < 0.01)
    }

    /// ProFlix's cards: a horizontal grid offered no height is as tall as its views.
    @Test
    func aHorizontalGridOfferedNoHeightIsAsTallAsItsViews() throws {
        let grid = List { ScrollView(.horizontal) { LazyHGrid(rows: [GridItem(.flexible())]) { Color.red.frame(minWidth: 200, maxWidth: 200, minHeight: 125, maxHeight: 125) } } }
        #expect(items(grid).contains { $0.kind == .fill && $0.frame[2] == 200 && $0.frame[3] == 125 })
    }

    /// ProFlix's disclaimer: the text over a scroll view says how far it is, as over any other view.
    @Test
    func aTextOverAScrollViewSaysHowFarItIs() throws {
        func gap(_ font: Font) throws -> CGFloat {
            let shown = items(VStack { Text("Over").font(font); ScrollView { Color.red.frame(width: 60, height: 40) } }.frame(maxHeight: .infinity, alignment: .top))
            let text = try #require(shown.first { $0.text == "Over" }), box = try #require(shown.first { $0.kind == .fill && $0.frame[2] == 60 })
            return box.frame[1] - text.frame[1] - text.frame[3]
        }
        let large = try gap(.largeTitle), title = try gap(.title), body = try gap(.body)
        #expect(abs(large - 21) < 0.5 && abs(title - 17.33) < 0.5 && abs(body - 10.67) < 0.5, "\(large) \(title) \(body)")
    }

    /// ProFlix's "See All": the accent's, in body type.
    @Test
    func aButtonInAPlainListsHeaderIsAsAnywhereElse() throws {
        let list = List { Section { Text("Row") } header: { HStack { Text("Head"); Button("All") {} } } }.listStyle(.plain)
        let run = try #require(items(list).first { $0.text == "All" }?.glyphs?.first)
        #expect(run.pointSize == 17 && run.weight == 0 && (run.color?.blue ?? 0) > 0.9)
        // It can be found and pressed: the header is not one element.
        let shown = _HeadlessRenderer(rootView: AnyView(list), width: 402, height: 874, scale: 3)
        shown.enableAccessibility()
        _ = shown.render()
        #expect(shown.accessibilityNodes().contains { $0.label == "All" && $0.actionable })
        #expect(shown.accessibilityNodes().contains { $0.label == "Head" })
    }

    /// SwiftLift's figures: a gradient's colours, letter by letter.
    @Test
    func aTextTakesAGradientsColours() throws {
        let gradient = LinearGradient(colors: [.red, .blue], startPoint: .leading, endPoint: .trailing)
        for text in [AnyView(Text("WWWWWW").foregroundStyle(gradient))] {
            let runs = try #require(items(text).first { $0.text == "WWWWWW" }?.glyphs)
            #expect(runs.count == 6)
            let first = try #require(runs.first?.color), last = try #require(runs.last?.color)
            #expect(first.red > 0.8 && first.blue < 0.4 && last.blue > 0.8 && last.red < 0.4)
        }
    }

    @Test
    func aGroupedSectionIsClosedByFullWidthLines() {
        let full = wideList(.grouped).lines.filter { $0.minX == 0 && $0.maxX == 402 }
        #expect(full.count == 4)
    }

    @Test
    func aListsButtonIsInTheAccentColourOnlyInGroupedLists() throws {
        #expect(try #require(wideList(.insetGrouped).colour("Press")).blue > 0.9)
        #expect(try #require(wideList(.grouped).colour("Press")).blue > 0.9)
        for black in [wideList(.plain).colour("Press"), wideList(.inset).colour("Press"), wideList(.sidebar).colour("Press")] {
            #expect(try #require(black).blue == 0)
        }
    }

    @Test
    func aListsBackgroundGoesOnUnderTheBar() throws {
        let items = renderer(NavigationStack { List { Text("Row") }.navigationTitle("Title") }).render().items
        let background = try #require(items.first { $0.kind == .fill && ($0.color.map { abs($0.blue - 247.0 / 255) < 0.002 } ?? false) })
        #expect(background.frame[1] == 0 && background.frame[3] == 844)
    }

    /// Rows as the oracle draws them under a large title (motu's RowHeightProbe, capture 51336562188).
    private struct Rows: View {
        var body: some View {
            NavigationStack {
                List {
                    Color.blue.frame(width: 60, height: 34)
                    Color.blue.frame(width: 60, height: 60)
                    HStack { Color.blue.frame(width: 60, height: 60); Text("Beside") }
                    VStack(alignment: .leading) { Text("Over"); Text("Under") }
                    Text("Last")
                }
                .navigationTitle("Rows")
            }
        }
    }

    @Test
    func aRowGrowsAroundWhatIsTallerThanItAndBeginsItsSeparatorAtItsText() throws {
        let items = _HeadlessRenderer(rootView: AnyView(Rows()), width: 402, height: 874, scale: 3).render().items
        let boxes = items.filter { $0.kind == .fill && $0.frame[2] == 60 }.map { $0.frame }
        try #require(boxes.count == 3)
        // 34 in a 44-point row; 60 with 11 above and below.
        #expect(abs(boxes[1][1] - boxes[0][1] - (34 + 5 + 11)) < 0.5)
        #expect(abs(boxes[2][1] - boxes[1][1] - 82) < 0.5)
        let lines = items.filter { $0.kind == .fill && $0.frame[3] < 0.5 && $0.frame[3] > 0 }.map { $0.frame }
        #expect(lines.map { $0[0].rounded() } == [40, 40, 108, 40])
        #expect(lines.allSatisfy { abs($0[0] + $0[2] - 382) < 0.5 })
    }

    /// `VerticalAlignment.firstTextBaseline`: the topmost text baseline in a view, in the view's coordinates.
    @Test
    func aStacksGuidesAreWhereItsChildrenAre() throws {
        let items = renderer(HStack(alignment: .firstTextBaseline) {
            VStack { Color.red.frame(width: 20, height: 30); Text("Under") }
            Text("Beside")
        }).render().items
        func top(_ text: String) throws -> CGFloat { try #require(items.first { $0.text == text }).frame[1] }
        #expect(try abs(top("Beside") - top("Under")) < 0.5)
    }

    @Test
    func aListsFirstRowBeginsAtALargeTitlesEnd() throws {
        func top<V: View>(_ list: V) throws -> CGFloat {
            let items = _HeadlessRenderer(rootView: AnyView(NavigationStack { list }), width: 402, height: 874, scale: 3).render().items
            return try #require(items.first { $0.text == "Row" }).frame[1]
        }
        let list = List { Text("Row") }.navigationTitle("Title")
        let under = try top(list), inline = try top(list.navigationBarTitleDisplayMode(.inline))
        // 52 for the large title, and 35 kept over the section only under an inline one.
        #expect(abs(under - inline - (52 - 35)) < 0.5)
        // Below something else on the page, a list keeps its gap.
        let below = try top(VStack(spacing: 0) { Color.red.frame(height: 50); List { Text("Row") } }.navigationTitle("Title"))
        #expect(abs(below - under - (50 + 35)) < 0.5)
    }

    @Test
    func aRowsThingsAreReadOneByOne() {
        let all = labels(renderer(Rows()))
        #expect(all.contains("Over") && all.contains("Under") && !all.contains("Over, Under"))
        #expect(all.contains("Beside"))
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
    func aTabHidesTheTabBar() {
        let route = Route(), r = renderer(OwnBar(route: route))
        #expect(labels(r).contains("Screen") && !labels(r).contains("One"))
        route.shown = true
        _ = r.render()
        #expect(labels(r).contains("One"))
        // As an app says it for every tab bar (UITabBar.appearance().isHidden): a tab's own word goes first.
        _HeadlessTabBar.isHiddenByDefault = { true }
        defer { _HeadlessTabBar.isHiddenByDefault = { false } }
        #expect(!labels(renderer(Tabs())).contains("One"))
        #expect(labels(renderer(OwnBar(route: route))).contains("One"))
    }

    @Test
    func aStoredValueUpdatesEveryViewThatReadsIt() {
        UserDefaults.standard.removeObject(forKey: Stored.key)
        defer { UserDefaults.standard.removeObject(forKey: Stored.key) }
        let r = renderer(Stored())
        #expect(labels(r).contains("Stored 0"))
        press("Add", in: r)
        #expect(labels(r).contains("Stored 1"))
    }

    @Test
    func aStoredValueOfAnObjectUpdatesItsViews() {
        UserDefaults.standard.removeObject(forKey: Stored.key)
        defer { UserDefaults.standard.removeObject(forKey: Stored.key) }
        let r = renderer(Settings())
        press("Add", in: r)
        #expect(labels(r).filter { $0 == "Kept 1" }.count == 2, "\(labels(r))")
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

    /// A sheet pulled down goes, unless its content says it may not.
    @Test(arguments: [false, true])
    func aSheetPulledDownIsDismissed(disabled: Bool) {
        let r = _HeadlessRenderer(rootView: AnyView(Sheeted(disabled: disabled)), width: 300, height: 700, scale: 1, touches: true)
        _ = r.render()
        for _ in 0 ..< 40 { _ = r.renderFrame(after: 0.05) }
        #expect(r.render().items.contains { $0.text == "Sheet" })
        var t = r.currentTime
        r.touch(.began, id: 1, at: CGPoint(x: 150, y: 80), time: t)
        for i in 1 ... 10 {
            t += 0.05
            _ = r.renderFrame(after: 0.05)
            r.touch(.moved, id: 1, at: CGPoint(x: 150, y: 80 + 45 * CGFloat(i)), time: t)
        }
        r.touch(.ended, id: 1, at: CGPoint(x: 150, y: 530), time: t + 0.05)
        for _ in 0 ..< 40 { _ = r.renderFrame(after: 0.05) }
        #expect(r.render().items.contains { $0.text == "Sheet" } == disabled)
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

    private struct Item: Identifiable { var id: String }

    /// A collection of items that is itself one of a list's sections (Core Data's sectioned results).
    private struct Group: Identifiable, RandomAccessCollection {
        let id: Int
        let items: [Item]
        var startIndex: Int { 0 }
        var endIndex: Int { items.count }
        subscript(position: Int) -> Item { items[position] }
    }

    @Test func sectionsThatComeToAList() throws {
        struct Page: View {
            @State private var groups: [Group] = []
            var body: some View {
                List {
                    Button("Add") { groups = [Group(id: 1, items: [Item(id: "Row A"), Item(id: "Row B")])] }
                    ForEach(groups) { group in
                        Section(header: Text("Head")) {
                            ForEach(group) { Text($0.id) }.onDelete { _ in }
                        }
                    }
                }
            }
        }
        let renderer = renderer(Page())
        press("Add", in: renderer)
        #expect(["HEAD", "Row A", "Row B"].allSatisfy(labels(renderer).contains))
    }

    /// A list in a tab opened later, of sections that come of data, with rows after them (motu's maby, run 51936490132).
    @Test func sectionsInATabOpenedLater() {
        struct Page: View {
            var body: some View {
                TabView {
                    Text("One").tabItem { Text("First") }
                    List {
                        Text("Top")
                        ForEach([1, 2], id: \.self) { n in Section(header: Text("Head")) { Text("Row \(n)") } }
                        ForEach([1], id: \.self) { _ in Text("After") }
                    }
                    .tabItem { Text("Second") }
                }
            }
        }
        let renderer = renderer(Page())
        for _ in 0 ..< 10 { _ = renderer.renderFrame(after: 0.1) }
        press("Second", in: renderer)
        #expect(["Top", "HEAD", "Row 1", "Row 2", "After"].allSatisfy(labels(renderer).contains))
    }

    /// An emoji is as wide as iOS's, whatever the font's (motu's recording of open-habit-tracker, run 51474481705: 23
    /// points at 17).
    @Test func anEmojiIsAsWideAsIOSs() throws {
        let nodes = renderer(HStack(spacing: 0) { Text("🧷").font(.system(size: 17)); Text("After") }).accessibilityNodes()
        func x(_ label: String) throws -> CGFloat { try #require(nodes.first { $0.label == label }?.frame?[0]) }
        #expect(abs(try x("After") - (try x("🧷")) - 23) < 0.5)
    }

    /// A publisher that sends as soon as it is subscribed to sets the view's state (motu's maby).
    @Test func aValuePublishedAtOnce() throws {
        struct Page: View {
            @State private var last = "None"
            @State private var values: [String] = []
            var body: some View {
                VStack {
                    Text("Last: \(last)")
                    Button("Add") { values = ["One"] }
                }
                .onReceive(values.publisher) { last = $0 }
            }
        }
        let renderer = renderer(Page())
        press("Add", in: renderer)
        #expect(labels(renderer).contains("Last: One"))
    }

    /// Tags put in lines by their guides, as they are asked (motu's Racoon-Account-Book, run 51936490132).
    @Test func aStackIsAsLargeAsItsGuidesPlaceItsViews() throws {
        struct Page: View {
            var body: some View {
                VStack(spacing: 0) {
                    ZStack(alignment: .topLeading) {
                        ForEach(0 ..< 3) { index in
                            Color.red.frame(width: 50, height: 20)
                                .alignmentGuide(.top) { _ in CGFloat(-20 * index) }
                        }
                    }
                    Text("After")
                }
            }
        }
        let after = try #require(renderer(Page()).accessibilityNodes().first { $0.label == "After" }?.frame)
        let alone = try #require(renderer(VStack(spacing: 0) { Color.red.frame(width: 50, height: 60); Text("After") }).accessibilityNodes().first { $0.label == "After" }?.frame)
        #expect(after == alone)
    }
}
#endif
