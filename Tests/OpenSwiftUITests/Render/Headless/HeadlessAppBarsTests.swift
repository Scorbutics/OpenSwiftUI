//
//  HeadlessAppBarsTests.swift
//  OpenSwiftUITests
//
//  Bars, sections and alerts as apps use them, where the oracle's recordings of those apps have them (motu's
//  ios-apps run 51463261083: Weather, CoronaVirusTracker, github-contributions, NYTimes and cronica on an iPhone
//  16 Pro).

#if !canImport(Darwin)
import Foundation
@_spi(Headless) import OpenSwiftUI
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
import Testing

private struct Asking: View {
    @State private var isShown = true
    @State private var name = ""

    var body: some View {
        Text("Under").alert("Title", isPresented: $isShown) {
            TextField("Name", text: $name)
            Button("Add") {}
            Button("Cancel", role: .cancel) {}
        } message: { Text("Message") }
    }
}

private struct Sheeted<Content: View>: View {
    @State private var isShown = true
    @ViewBuilder var content: () -> Content

    var body: some View { Text("Under").sheet(isPresented: $isShown, content: content) }
}

@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessAppBarsTests {
    /// An iPhone 16 Pro's window.
    private func renderer<V: View>(_ view: V) -> _HeadlessRenderer {
        _HeadlessNavigation.reset()
        let safeArea = EdgeInsets(top: 62, leading: 0, bottom: 34, trailing: 0)
        var environment = EnvironmentValues()
        environment._headlessWindow = _HeadlessWindow(
            size: CGSize(width: 402, height: 874), safeArea: safeArea, statusBarHeight: 56 + 1.0 / 3
        )
        let renderer = _HeadlessRenderer(
            rootView: AnyView(view.environment(\.horizontalSizeClass, .compact)), width: 402, height: 874, scale: 3, safeArea: safeArea, environment: environment
        )
        renderer.enableAccessibility()
        _ = renderer.render()
        return renderer
    }

    /// The frame an element is read with, in points.
    private func frame(_ label: String, in renderer: _HeadlessRenderer) throws -> CGRect {
        _ = renderer.render()
        let nodes = renderer.accessibilityNodes()
        let f = try #require(nodes.last { $0.label == label }?.frame, "\(nodes.compactMap(\.label))")
        return CGRect(x: f[0], y: f[1], width: f[2], height: f[3])
    }

    private func text(_ text: String, in renderer: _HeadlessRenderer) throws -> CGRect {
        let items = renderer.render().items
        let f = try #require(items.last { $0.text == text }, "\(items.compactMap(\.text))").frame
        return CGRect(x: f[0], y: f[1], width: f[2], height: f[3])
    }

    private func press(_ label: String, in renderer: _HeadlessRenderer) throws {
        let id = try #require(renderer.accessibilityNodes().first { $0.label == label && $0.actionable }?.id)
        _ = renderer.performAccessibilityAction(on: id)
        for _ in 0 ..< 60 { _ = renderer.renderFrame(after: 1.0 / 60) }
    }

    @Test
    func aSectionWithoutAFooterKeepsAFootersRoomBeforeTheNextHeader() throws {
        let r = renderer(NavigationStack {
            List {
                Section("One") { Text("Row") }
                Section { Text("Last") } header: { Text("Two") } footer: { Text("Foot") }
                Section("Three") { Text("End") }
            }.navigationTitle("Title")
        })
        let row = try frame("Row", in: r), two = try frame("TWO", in: r)
        #expect(abs(two.minY - row.maxY - 17.67) < 0.4)
        #expect(abs(try frame("THREE", in: r).minY - (try frame("Foot", in: r)).maxY) < 0.4)
    }

    @Test
    func aBarsButtonsHaveRoomAroundTheirLabels() throws {
        let r = renderer(NavigationStack {
            Text("Root").navigationTitle("Title").toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Edit") {} }
                ToolbarItemGroup(placement: .topBarTrailing) { Button("One") {}; Button("Two") {} }
            }
        })
        let edit = try frame("Edit", in: r), label = try text("Edit", in: r)
        #expect(abs(edit.minX - 16) < 0.4 && abs(edit.maxX - label.maxX - 8) < 0.7)
        #expect(abs(edit.height - 28.33) < 0.4 && abs(edit.minY - 64.33) < 0.4)
        let one = try frame("One", in: r), two = try frame("Two", in: r)
        #expect(abs(two.maxX - 386) < 0.4 && abs(two.minX - one.maxX - 8) < 0.4)
    }

    @Test
    func aPageSheetsBarIsTallerThanAScreens() throws {
        let r = renderer(Sheeted {
            NavigationView {
                Text("Root").navigationTitle("Add").toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") {} }
                }
            }
        })
        for _ in 0 ..< 60 { _ = r.renderFrame(after: 1.0 / 60) }
        #expect(abs(try frame("Cancel", in: r).minY - 86) < 0.4)
        #expect(abs(try frame("Add", in: r).minY - 131.67) < 1)
    }

    @Test
    func anInlineLargeTitleIsBesideTheBarsItems() throws {
        let r = renderer(NavigationStack {
            List { Section("Head") { Text("Row") } }.navigationTitle("Title").toolbarTitleDisplayMode(.inlineLarge)
        })
        #expect(abs(try frame("Title", in: r).minY - 70) < 1)
        #expect(abs(try frame("HEAD", in: r).minY - 118.33) < 0.4)
    }

    @Test
    func aPushedTitleIsDisplayedAsTheOneUnderItUnlessItSays() throws {
        func height(root: NavigationBarItem.TitleDisplayMode, pushed: NavigationBarItem.TitleDisplayMode) throws -> CGFloat {
            let r = renderer(NavigationStack {
                NavigationLink("Go") { Text("Page").navigationTitle("Pushed").navigationBarTitleDisplayMode(pushed) }
                    .navigationTitle("A long title indeed").navigationBarTitleDisplayMode(root)
            })
            try press("Go", in: r)
            // Beside a title in the middle, there is no room for a long one.
            #expect(r.render().items.contains { $0.text == "Back" } == (try frame("Pushed", in: r).height < 30))
            return try frame("Pushed", in: r).height
        }
        #expect(try height(root: .inline, pushed: .automatic) < 30)
        #expect(try height(root: .large, pushed: .automatic) > 30)
        #expect(try height(root: .inline, pushed: .large) > 30)
    }

    @Test
    func aBackButtonIsTheBarsHeightFromItsEdge() throws {
        let r = renderer(NavigationStack {
            NavigationLink("Go") { Text("Page").navigationTitle("Pushed") }.navigationTitle("Weather")
        })
        try press("Go", in: r)
        let back = try frame("Weather", in: r)
        #expect(abs(back.minX) < 0.4 && abs(back.minY - 56.33) < 0.4 && abs(back.height - 44) < 0.4)
        #expect(abs(try text("Weather", in: r).minX - 31) < 0.4)
    }

    @Test
    func whatIsOverAStacksContentIsCentredAboveTheTabBar() throws {
        let r = renderer(TabView {
            NavigationStack {
                ScrollView { Color.clear.frame(height: 1) }
                    .overlay { Text("Middle") }
                    .navigationTitle("Title")
            }.tabItem { Text("Tab") }
        })
        #expect(abs(try text("Middle", in: r).midY - (152.33 + 791) / 2) < 1)
        let container = renderer(TabView {
            NavigationStack {
                ScrollView { Text("Middle").containerRelativeFrame(.vertical) }.navigationTitle("Title")
            }.tabItem { Text("Tab") }
        })
        #expect(abs(try text("Middle", in: container).midY - (152.33 + 791) / 2) < 1)
    }

    @Test
    func anAlertsFieldIsOverItsButtonsAndTheCancellingOneComesFirst() throws {
        let r = renderer(Asking())
        for _ in 0 ..< 60 { _ = r.renderFrame(after: 1.0 / 60) }
        let title = try frame("Title", in: r), cancel = try frame("Cancel", in: r), add = try frame("Add", in: r)
        #expect(abs(cancel.minY - title.minY - 107) < 2)
        #expect(abs(cancel.minX - 66) < 0.4 && abs(add.minX - 201.33) < 0.7 && cancel.minY == add.minY)
        #expect(abs(try text("Name", in: r).minX - 89) < 0.7)
    }

    @Test
    func anUnavailableViewsButtonIsSmall() throws {
        let r = renderer(ContentUnavailableView { Text("None") } actions: { Button("Retry") {}.buttonStyle(.borderedProminent) })
        #expect(abs(try frame("Retry", in: r).height - 28) < 0.7)
    }

    /// Harbour's menu (run 51474481705): 250 wide under its button's trailing edge, rows of 44, 8 between sections.
    @Test
    func aBarsMenuHangsFromItsButtonInRowsOf44() throws {
        let r = renderer(NavigationStack {
            Text("Root").navigationTitle("Title").toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Section {
                            Toggle(isOn: .constant(false)) { Label("Active Endpoint Only", systemImage: "tag") }
                            Button("Second") {}
                        }
                        Section { Button { } label: { Label("Settings", systemImage: "gear") } }
                    } label: { HStack { Text("More") } }
                }
            }
        })
        let more = try frame("More", in: r)
        #expect(abs(more.maxX - 394) < 0.4 && abs(more.minY - 56.33) < 0.4 && abs(more.height - 44) < 0.4)
        #expect(abs(more.width - (try text("More", in: r)).width - 19) < 0.4)
        try press("More", in: r)
        let toggle = try #require(r.accessibilityNodes().last { $0.label == "Active Endpoint Only" }?.frame)
        #expect(abs(toggle[0] - 144) < 0.4 && abs(toggle[1] - 100.67) < 0.4 && abs(toggle[2] - 250) < 0.4)
        #expect(abs(toggle[3] - 43.67) < 0.4)
        let second = try frame("Second", in: r), settings = try frame("Settings", in: r)
        #expect(abs(second.minY - 144.67) < 0.4 && abs(settings.minY - 196.33) < 0.4)
        #expect(abs(try text("Settings", in: r).minX - 160) < 0.7)
    }

    /// The same menu as Harbour writes it (the same run): a divider among the rows is the gap between two sections.
    @Test
    func aDividerInAMenuIsTheGapBetweenSections() throws {
        let r = renderer(NavigationStack {
            Text("Root").navigationTitle("Title").toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("First") {}
                        Button("Second") {}
                        Divider()
                        Button("Settings") {}
                    } label: { HStack { Text("More") } }
                }
            }
        })
        try press("More", in: r)
        #expect(abs(try frame("Settings", in: r).minY - 196.33) < 0.4)
    }

    /// Harbour's lists (the same run): the list's own background is hidden, the app's is behind the whole page, with
    /// rows and with none.
    @Test(arguments: [0, 2])
    func aListsHiddenBackgroundShowsTheAppsBehindTheWholePage(rows: Int) {
        let r = renderer(NavigationStack {
            List { ForEach(0 ..< rows, id: \.self) { Text("Row \($0)") } }
                .scrollContentBackground(.hidden)
                .background(.green, ignoresSafeAreaEdges: .all)
                .navigationTitle("Title")
        })
        let whole = r.render().items.filter { $0.text == nil && $0.color != nil && $0.frame == [0, 0, 402, 874] }
        #expect(whole.count == 1)
    }

    /// PostDemo's bar (the same run): its leading item is as wide as the screen, its inline title is not there.
    @Test
    func aTitleWithNoRoomBesideTheBarsItemsIsNotShown() {
        func shown(_ width: CGFloat) -> Bool {
            let r = renderer(NavigationStack {
                Text("Root").navigationTitle("Title").navigationBarTitleDisplayMode(.inline).toolbar {
                    ToolbarItem(placement: .topBarLeading) { Color.red.frame(width: width, height: 20) }
                }
            })
            for _ in 0 ..< 5 { _ = r.renderFrame(after: 1.0 / 60) }
            return r.render().items.contains { $0.text == "Title" }
        }
        #expect(shown(60))
        #expect(!shown(402))
    }

    /// OpenScanner's field (the same run), asked for in the toolbar: under the bar, as the automatic one.
    @Test
    func aSearchFieldPlacedInTheToolbarIsUnderTheBar() throws {
        let r = renderer(NavigationStack {
            ZStack { Text("Root") }.searchable(text: .constant(""), placement: .toolbar).navigationTitle("Scans")
        })
        let field = try #require(r.accessibilityNodes().first { $0.label == "Search" }?.frame)
        #expect(abs(field[1] - 153.33) < 1.1 && abs(field[2] - 370) < 0.4)
    }

    /// Harbour's `.largeTitle.bold()` is as heavy as a bar's large title; text smaller than a title stays semibold.
    @Test
    func aTitlesBoldIsBold() {
        func weight(_ font: Font) -> CGFloat? {
            renderer(Text("a").font(font)).render().items.first { $0.text == "a" }?.glyphs?.first?.weight
        }
        #expect(weight(.largeTitle.bold()) == 0.4 && weight(.title2.bold()) == 0.4)
        #expect(weight(.title3.bold()) == 0.3 && weight(.body.bold()) == 0.3 && weight(.system(size: 34).bold()) == 0.3)
    }
}
#endif
