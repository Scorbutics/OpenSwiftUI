//
//  HeadlessUnseenAppsTests.swift
//  OpenSwiftUITests
//
//  What twenty apps not seen before asked for, where the oracle's recordings of them have it (motu's ios-apps runs
//  52525879179 and 52545438402, on an iPhone 16 Pro).

#if !canImport(Darwin)
import Foundation
@_spi(Headless) import OpenSwiftUI
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
import Testing

private struct Choosing: View {
    @State var chosen = "none"
    var options: [String]

    var body: some View {
        VStack {
            Spacer()
            HStack {
                Text("Choose")
                Spacer()
                Picker("Label", selection: $chosen) { ForEach(options, id: \.self) { Text($0) } }.pickerStyle(.menu)
            }
            .padding(36)
            Color.clear.frame(height: 160)
        }
    }
}

private final class Toasts: ObservableObject {
    @Published var said: String?
    @Published var tries = 0

    /// Said and unsaid at once, the second change delayed: as Wordle games show what they say.
    func say(_ text: String) {
        withAnimation { tries += 1 }
        withAnimation { said = text }
        withAnimation(.linear(duration: 0.2).delay(3)) { said = nil }
        tries = 0
    }
}

private struct ToastWords: View {
    let words: String

    var body: some View {
        if words != "" { Text("Toast \(words)") } else { Spacer() }
    }
}

private struct Toasting: View {
    @EnvironmentObject private var toasts: Toasts

    var body: some View {
        VStack {
            Button("Say") { toasts.say("Not a word") }
            NavigationView {
                Color.yellow.overlay(ToastWords(words: toasts.said ?? "").offset(y: 20), alignment: .top)
            }
            .navigationViewStyle(.stack)
        }
    }
}

@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessUnseenAppsTests {
    private func renderer<V: View>(_ view: V) -> _HeadlessRenderer {
        _HeadlessNavigation.reset()
        let safeArea = EdgeInsets(top: 62, leading: 0, bottom: 34, trailing: 0)
        var environment = EnvironmentValues()
        environment._headlessWindow = _HeadlessWindow(
            size: CGSize(width: 402, height: 874), safeArea: safeArea, statusBarHeight: 56 + 1.0 / 3
        )
        let renderer = _HeadlessRenderer(
            rootView: AnyView(view.environment(\.horizontalSizeClass, .compact)), width: 402, height: 874, scale: 3, safeArea: safeArea, environment: environment, touches: true
        )
        renderer.enableAccessibility()
        _ = renderer.render()
        return renderer
    }

    private func frame(_ label: String, in renderer: _HeadlessRenderer) throws -> CGRect {
        _ = renderer.render()
        let nodes = renderer.accessibilityNodes()
        let f = try #require(nodes.last { $0.label == label }?.frame, "\(nodes.compactMap(\.label))")
        return CGRect(x: f[0], y: f[1], width: f[2], height: f[3])
    }

    /// SwiftUIWebSockets: "Connect " is a space wider than "Connect" (69 points beside 64⅔).
    @Test
    func textsLastSpaceCounts() throws {
        let r = renderer(VStack { Text("Connect "); Text("Connect") })
        let (wide, bare) = (try frame("Connect ", in: r).width, try frame("Connect", in: r).width)
        #expect(wide > bare + 3 && wide < bare + 6)
    }

    /// As documented: what is dark becomes clear, and what is bright opaque.
    @Test
    func luminanceBecomesOpacity() throws {
        let r = renderer(HStack(spacing: 0) { Color.white; Color.black }.luminanceToAlpha().frame(width: 100, height: 50))
        let fills = r.render().items.compactMap { $0.color }
        #expect(fills.map { (Double($0.alpha) * 100).rounded() } == [100, 0])
    }

    /// Touchdown: a header before its section's two rows and a footer after them, each as tall as both.
    @Test
    func sectionInHorizontalGridHasLinesOfItsOwn() throws {
        let rows = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
        let r = renderer(LazyHGrid(rows: rows, spacing: 10) {
            Section {
                ForEach(0 ..< 3) { Color.red.frame(width: 100, height: 62).accessibilityElement().accessibilityLabel("cell \($0)") }
            } header: {
                Color.gray.frame(width: 85).accessibilityElement().accessibilityLabel("header")
            } footer: {
                Color.gray.frame(width: 85).accessibilityElement().accessibilityLabel("footer")
            }
        }.frame(height: 140))
        let header = try frame("header", in: r), footer = try frame("footer", in: r)
        let cells = try (0 ..< 3).map { try frame("cell \($0)", in: r) }
        #expect(header.height == 140)
        #expect(footer.height == 140)
        #expect(cells[0].minX == header.maxX + 10)
        #expect(abs(cells[1].minX - cells[0].minX) < 0.4)
        #expect(cells[1].minY > cells[0].maxY)
        #expect(cells[2].minX == cells[0].maxX + 10)
        #expect(footer.minX == cells[2].maxX + 10)
    }

    @Test
    func sectionHeaderSpansVerticalGrid() throws {
        let r = renderer(LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 0) {
            ForEach(0 ..< 2) { section in
                Section("Head \(section)") { ForEach(0 ..< 3) { Text("Cell \(section) \($0)") } }
            }
        })
        let heads = try (0 ..< 2).map { try frame("Head \($0)", in: r) }
        let first = try frame("Cell 0 0", in: r), third = try frame("Cell 0 2", in: r)
        #expect(heads.allSatisfy { $0.minX == 0 })
        #expect(first.minY >= heads[0].maxY - 0.4)
        #expect(third.minY >= first.maxY - 0.4)
        #expect(heads[1].minY >= third.maxY - 0.4)
    }

    /// Touchdown: "ADD TO CART" is on one line.
    @Test
    func buttonsTextTakesTheRoomOfItsSpacers() throws {
        let r = renderer(Button {} label: {
            Spacer()
            Text("Add to cart").font(.system(.title2, design: .rounded)).fontWeight(.bold).textCase(.uppercase)
            Spacer()
        }.padding(15).frame(width: 370))
        #expect(try frame("ADD TO CART", in: r).height < 40)
    }

    /// Bullseye: kerned letters are apart.
    @Test
    func kerningSpacesLetters() throws {
        let r = renderer(VStack { Text("letters").font(.footnote); Text("LETTERS").font(.footnote); Text("LETTERS ").kerning(2).font(.footnote) })
        #expect(abs(try frame("LETTERS ", in: r).width - (try frame("LETTERS", in: r).width) - 16) < 5)
    }

    @Test
    func linesKeepTheirRoom() throws {
        let r = renderer(VStack {
            Text("one").lineLimit(2, reservesSpace: true)
            Text("two\nlines")
            Text("three").lineLimit(1 ... 3)
        })
        let two = try frame("two\nlines", in: r).height
        #expect(abs(try frame("one", in: r).height - two) < 0.4)
        #expect(try frame("three", in: r).height < two)
    }

    /// ReActAgent's field for a question, and SignatureStudio's of one line.
    @Test
    func growingFieldKeepsItsLines() throws {
        let r = renderer(VStack(spacing: 0) {
            TextField("Ask", text: .constant(""), axis: .vertical).textFieldStyle(.roundedBorder).lineLimit(3 ... 6)
            TextField("Message", text: .constant(""), axis: .vertical).textFieldStyle(.roundedBorder)
        }.padding(.horizontal, 32))
        let ask = try frame("Ask", in: r), message = try frame("Message", in: r)
        #expect(ask.minX == 38 && ask.width == 326)
        #expect(abs(ask.height - 64.33) < 0.4)
        #expect(abs(message.height - 22) < 0.7)
    }

    /// ReActAgent: the keyboard is the system's, whatever the app says of its field's text.
    @Test
    func keysAreAsTallWhateverTheFieldKeeps() throws {
        func space(_ field: some View) throws -> [Double] {
            _HeadlessTextInput.reset()
            _HeadlessTextInput.showsKeyboard = true
            defer {
                _HeadlessTextInput.showsKeyboard = false
                _HeadlessTextInput.reset()
            }
            let r = _HeadlessRenderer(rootView: AnyView(field), width: 402, height: 874, scale: 1, touches: true)
            func turn() -> _HeadlessSnapshot {
                for _ in 0 ..< 3 { RunLoop.flushObservers() }
                return r.renderFrame(after: 1.0 / 60)
            }
            _ = turn()
            #expect(r.touch(.began, id: 0, at: CGPoint(x: 201, y: 437)))
            _ = turn()
            r.touch(.ended, id: 0, at: CGPoint(x: 201, y: 437))
            for _ in 0 ..< 60 { _ = turn() }
            let space = try #require(turn().items.last { $0.text == "space" })
            return space.frame.map { Double($0) }
        }
        let field = TextField("Ask", text: .constant(""), axis: .vertical)
        #expect(try space(field.lineLimit(3 ... 6).textCase(.uppercase)) == space(field))
    }

    /// PathMapper: a long menu is over its control, all but as long as the window, its first row marked.
    @Test
    func longMenuFillsTheWindow() throws {
        let options = (1 ... 30).map { "Room \($0)" }
        let r = renderer(Choosing(options: options))
        let control = try #require(r.accessibilityNodes().last { $0.traits.contains("button") })
        let box = try #require(control.frame)
        #expect(abs(box[3] - 28.67) < 0.4, "\(box)")
        _ = r.performAccessibilityAction(on: control.id)
        for _ in 0 ..< 60 { _ = r.render() }
        let first = try frame("Room 1", in: r), second = try frame("Room 2", in: r)
        #expect(abs(first.minY - 62) < 0.4, "\(first)")
        #expect(abs(second.minY - 106) < 0.4, "\(second)")
        #expect(abs(first.maxX - 382) < 0.4, "\(first)")
    }

    /// swipe-select-swiftui (run 52689017566): a segmented control in a bar is as wide as its symbols ask.
    @Test
    func segmentsInABarAreAsWideAsTheirWidest() throws {
        let r = renderer(NavigationStack {
            Text("Mail").navigationBarTitleDisplayMode(.inline).toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Picker("Strip", selection: .constant(0)) { Text("One").tag(0); Text("Longer").tag(1) }.pickerStyle(.segmented)
                }
            }
        })
        let one = try frame("One", in: r), longer = try frame("Longer", in: r)
        #expect(abs(one.width - longer.width) < 1.1 && one.width > 45, "\(one) \(longer)")
        #expect(abs(one.minX - 16) < 0.5, "\(one)")
    }

    /// SlidingPuzzle: what stretches in a lazy grid's row is as tall as the row.
    @Test
    func stretchingCellsAreAsTallAsTheirRow() throws {
        let r = renderer(LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())]) {
            Color.red.frame(height: 100)
            Text("Low").frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.blue)
            Color.red.frame(height: 100)
            Text("Low").background(Color.green)
        })
        let filled = r.render().items.filter { $0.text == nil && $0.frame[2] > 5 }.map { $0.frame.map { Double($0) } }
        try #require(filled.count == 4, "\(filled)")
        #expect(filled[1][3] == 100 && filled[1][1] == filled[0][1], "\(filled)")
        #expect(filled[3][3] < 30, "\(filled)")
    }

    /// Movies: links in what a row scrolls show no disclosure indicator.
    @Test
    func linksInWhatARowScrollsHaveNoIndicator() throws {
        let r = renderer(NavigationStack {
            List {
                ScrollView(.horizontal) { HStack(spacing: 0) {
                    NavigationLink { Text("A") } label: { Color.red.frame(width: 60, height: 60).accessibilityLabel("A") }
                    NavigationLink { Text("B") } label: { Color.red.frame(width: 60, height: 60).accessibilityLabel("B") }
                } }
            }
        })
        let a = try frame("A", in: r), b = try frame("B", in: r)
        #expect(a.width == 60 && b.minX - a.minX == 60, "\(a) \(b)")
    }

    /// Wordle: what is said and unsaid in one action is drawn until the second change's delay is over.
    @Test(arguments: [false, true])
    func whatIsSaidAndUnsaidAtOnceIsSeen(touched: Bool) throws {
        let r = renderer(Toasting().environmentObject(Toasts()))
        if touched {
            let say = try frame("Say", in: r)
            r.touch(.began, id: 0, at: CGPoint(x: say.midX, y: say.midY))
            _ = r.renderFrame(after: 1.0 / 60)
            r.touch(.ended, id: 0, at: CGPoint(x: say.midX, y: say.midY))
        } else {
            let say = try #require(r.accessibilityNodes().first { $0.label == "Say" }?.id)
            #expect(r.performAccessibilityAction(on: say))
        }
        func isSaid(after: Double) -> Bool {
            for _ in 0 ..< Int(after * 30) { _ = r.renderFrame(after: 1.0 / 30) }
            return r.renderFrame(after: 0.001).items.contains { $0.text == "Toast Not a word" }
        }
        #expect(isSaid(after: 1))
        #expect(!isSaid(after: 3.5))
    }

    /// ExpandableText: words of any direction start at the right where the layout runs from there.
    @Test
    func linesStartAtTheRightInAnArabicLayout() throws {
        let text = Text("Lorem ipsum dolor sit amet\nLorem").frame(width: 300)
        func lines(_ view: some View) -> [Double] {
            renderer(view).render().items.first { $0.text?.hasPrefix("Lorem") == true }?.glyphs?.map { Double($0.x) } ?? []
        }
        let left = lines(text), right = lines(text.environment(\.layoutDirection, .rightToLeft))
        #expect(left.last == 0)
        #expect((right.last ?? 0) > 100, "\(right)")
    }

    // The ones below: motu's ios-apps run 52720735771.

    /// amazing-recipes: several items of the bottom bar with no spacer among them are at its start; a lone one is in its middle.
    @Test
    func severalItemsOfTheBottomBarStartIt() throws {
        let two = renderer(NavigationStack {
            Text("Page").toolbar {
                ToolbarItem(placement: .bottomBar) { Button {} label: { Label { Text("Add") } icon: { Color.red.frame(width: 22 + 2.0 / 3, height: 22) } } }
                ToolbarItem(placement: .bottomBar) { Button("Edit") {} }
            }
        })
        let edit = try frame("Edit", in: two)
        #expect(abs(edit.minX - 44) < 1, "\(edit)")
        let one = renderer(NavigationStack { Text("Page").toolbar { ToolbarItem(placement: .bottomBar) { Button("Edit") {} } } })
        let lone = try frame("Edit", in: one)
        #expect(abs(lone.midX - 201) < 1, "\(lone)")
    }

    /// TwitterClone: an empty title said to be inline leaves no bar.
    @Test
    func anEmptyInlineTitleHasNoBar() throws {
        func top(_ title: String) throws -> CGFloat {
            try frame("Row", in: renderer(NavigationView { Text("Row").frame(maxHeight: .infinity, alignment: .top).navigationBarTitle(title, displayMode: .inline) })).minY
        }
        let named = try top("Home"), empty = try top("")
        #expect(named - empty > 38, "\(named) \(empty)")
    }

    /// memento: the dots of pages that ignore the safe area are at the screen's end.
    @Test
    func theDotsOfPagesThatIgnoreTheSafeAreaAreAtTheEnd() throws {
        func dots(_ isIgnoring: Bool) throws -> CGFloat {
            let pages = TabView { Text("A"); Text("B") }.tabViewStyle(.page)
            let r = isIgnoring ? renderer(pages.ignoresSafeArea()) : renderer(pages)
            return try frame("Page 1 of 2", in: r).midY
        }
        let end = try dots(true), clear = try dots(false)
        #expect(abs(end - 851.7) < 4, "\(end)")
        #expect(abs(clear - 815) < 1, "\(clear)")
    }

    /// Connect-4 and an-app-from-scratch: a character of Chinese is less than its em wide in large text.
    @Test
    func aChineseCharactersWidthIsIOSs() throws {
        for (size, wide) in [(17.0, 17.0), (28, 26.67), (34, 32)] {
            for text in ["米", "の"] {
                let ten = String(repeating: text, count: 10)
                let width = try frame(ten, in: renderer(Text(ten).font(.system(size: size)).fixedSize())).width
                #expect(abs(width / 10 - wide) < 0.1, "\(text) at \(size): \(width / 10)")
            }
        }
    }

    /// InshortsCloneApp: a stack in a page has its bar under the whole safe area, 5⅔ lower than one that fills the window.
    @Test
    func aStacksBarInAPageIsUnderTheSafeArea() throws {
        let stack = NavigationStack { Text("Story").navigationTitle("Top Stories").navigationBarTitleDisplayMode(.inline) }
        let alone = try frame("Top Stories", in: renderer(stack)).midY
        let paged = try frame("Top Stories", in: renderer(TabView { stack }.tabViewStyle(.page(indexDisplayMode: .never)))).midY
        #expect(abs(paged - alone - (62 - 56 - 1.0 / 3)) < 0.1, "\(alone) \(paged)")
    }

    /// CaffeinePal: what a sideways scroll view leaves past its safe area shows there, and answers.
    @Test
    func theNextCardShowsInTheSidesSafeArea() throws {
        var pressed: [Int] = []
        let cards = ScrollView(.horizontal) {
            HStack(spacing: 10) { ForEach(0 ..< 3) { i in Button { pressed.append(i) } label: { Color.red.frame(width: 370, height: 200) } } }
        }
        let r = renderer(cards.safeAreaPadding(.horizontal, 16))
        for x in [399.0, 200] {
            r.touch(.began, id: 1, at: CGPoint(x: x, y: 450), time: r.currentTime); _ = r.renderFrame(after: 0.05)
            r.touch(.ended, id: 1, at: CGPoint(x: x, y: 450), time: r.currentTime)
            for _ in 0 ..< 10 { _ = r.renderFrame(after: 0.05) }
        }
        #expect(pressed == [1, 0])
    }

    /// motu's Paged: pages told to ignore the safe area in a navigation stack are in the middle of what is left without.
    @Test
    func pagesThatIgnoreTheSafeAreaInAStackAreInItsMiddle() throws {
        let rows = ScrollView { VStack(spacing: 0) { ForEach(0 ..< 40) { Text("Row \($0)").frame(height: 30) } } }
        let pages = TabView { rows; Text("two") }.tabViewStyle(.page(indexDisplayMode: .never))
        func first(_ view: some View) throws -> CGFloat { try frame("Row 0", in: renderer(view)).minY }
        let inline = try first(NavigationStack { pages.ignoresSafeArea().navigationTitle("T").navigationBarTitleDisplayMode(.inline) })
        let clear = try first(NavigationStack { pages.navigationTitle("T").navigationBarTitleDisplayMode(.inline) })
        let end = try first(NavigationStack { pages.ignoresSafeArea(edges: .bottom).navigationTitle("T").navigationBarTitleDisplayMode(.inline) })
        let large = try first(NavigationStack { pages.ignoresSafeArea().navigationTitle("T") })
        let alone = try first(pages.ignoresSafeArea())
        let tabs = try first(NavigationStack { TabView { rows.tabItem { Text("One") } }.ignoresSafeArea().navigationTitle("T").navigationBarTitleDisplayMode(.inline) })
        for (found, asked) in [(tabs, 105.2), (inline, 37.8), (clear, 105.2), (end, 88.2), (large, 63.8), (alone, 66.8)] {
            #expect(abs(found - asked) < 0.6, "\(found) \(asked)")
        }
    }

    // MARK: - The eighth batch (motu's ios-apps run 52839443848)

    private struct Pushed<Page: View>: View {
        var title: String
        @ViewBuilder var page: Page
        @State private var path = [1]

        var body: some View {
            NavigationStack(path: $path) {
                Text("Root").navigationTitle(title).navigationBarTitleDisplayMode(.inline).navigationDestination(for: Int.self) { _ in page }
            }
        }
    }

    private func texts(in renderer: _HeadlessRenderer) -> [String] { renderer.renderFrame(after: 0).items.compactMap(\.text) }

    /// CatCodes: an item after the back button leaves it no room for the title of the page before.
    @Test
    func anItemBesideTheBackButtonLeavesItLessRoom() {
        func shown(_ hasItem: Bool) -> [String] {
            texts(in: renderer(Pushed(title: "HTTP Codes") {
                Text("Page").navigationTitle("404 Not Found").navigationBarTitleDisplayMode(.inline)
                    .toolbar { if hasItem { ToolbarItem(placement: .topBarLeading) { Color.red.frame(width: 22, height: 22) } } }
            }))
        }
        #expect(shown(false).contains("HTTP Codes"))
        #expect(shown(true).contains("Back") && !shown(true).contains("HTTP Codes"))
        let large = texts(in: renderer(Pushed(title: "HTTP Codes") {
            List { Text("Row") }.navigationTitle("All statuses").toolbar { ToolbarItem(placement: .navigationBarLeading) { Button {} label: { Color.red.frame(width: 25, height: 22) } } }
        }))
        #expect(large.contains("Back") && !large.contains("HTTP Codes"), "\(large)")
    }

    /// CatCodes: what a page has in its bar is not over the page a stack in it has pushed.
    @Test
    func aStackInAPageTakesTheBarOnceItHasPushed() {
        let r = renderer(Pushed(title: "Outer") { Pushed(title: "Inner") { Text("Leaf") } })
        #expect(texts(in: r).contains("Leaf"))
        #expect(!texts(in: r).contains("Outer"))
    }

    /// CatCodes, flight-log: a pushed page's search field is out of sight till its content is pulled down.
    @Test
    func aPushedPagesSearchFieldComesWithAPull() {
        struct Page: View {
            var placement = SearchFieldPlacement.automatic
            @State var text = ""
            var body: some View { List(0 ..< 30, id: \.self) { Text("Row \($0)") }.navigationTitle("Rows").searchable(text: $text, placement: placement, prompt: "Find") }
        }
        #expect(texts(in: renderer(NavigationStack { Page() })).contains("Find"))
        #expect(texts(in: renderer(Pushed(title: "Root") { Page(placement: .navigationBarDrawer(displayMode: .always)) })).contains("Find"))
        let r = renderer(Pushed(title: "Root") { Page() })
        #expect(!texts(in: r).contains("Find"))
        r.touch(.began, id: 1, at: CGPoint(x: 200, y: 300), time: r.currentTime)
        for i in 1 ... 10 { _ = r.renderFrame(after: 0.02); r.touch(.moved, id: 1, at: CGPoint(x: 200, y: 300 + CGFloat(i) * 12), time: r.currentTime) }
        _ = r.renderFrame(after: 0.02)
        r.touch(.ended, id: 1, at: CGPoint(x: 200, y: 420), time: r.currentTime)
        for _ in 0 ..< 40 { _ = r.renderFrame(after: 0.05) }
        #expect(texts(in: r).contains("Find"))
    }

    /// flight-log: a root's search field goes with the first of what is scrolled, then the large title.
    @Test
    func aRootsSearchFieldScrollsAway() throws {
        struct Page: View {
            var placement = SearchFieldPlacement.automatic
            @State var text = ""
            var body: some View { NavigationStack { List(0 ..< 60, id: \.self) { Text("Row \($0)") }.navigationTitle("Rows").searchable(text: $text, placement: placement, prompt: "Find") } }
        }
        func scrolled(_ page: Page) -> _HeadlessRenderer {
            let r = renderer(page)
            _ = r.renderFrame(after: 0)
            r.touch(.began, id: 1, at: CGPoint(x: 200, y: 700), time: r.currentTime)
            for i in 1 ... 20 { _ = r.renderFrame(after: 0.05); r.touch(.moved, id: 1, at: CGPoint(x: 200, y: 700 - CGFloat(i) * 15), time: r.currentTime) }
            for _ in 0 ..< 10 { _ = r.renderFrame(after: 0.05); r.touch(.moved, id: 1, at: CGPoint(x: 200, y: 400), time: r.currentTime) }
            r.touch(.ended, id: 1, at: CGPoint(x: 200, y: 400), time: r.currentTime)
            for _ in 0 ..< 20 { _ = r.renderFrame(after: 0.05) }
            return r
        }
        #expect(!texts(in: scrolled(Page())).contains("Find"))
        #expect(texts(in: scrolled(Page(placement: .navigationBarDrawer(displayMode: .always)))).contains("Find"))
        // What is scrolled is under the finger, whatever the bar does.
        func row(_ page: Page) throws -> CGFloat { try frame("Row 14", in: scrolled(page)).minY }
        #expect(abs(try row(Page()) - row(Page(placement: .navigationBarDrawer(displayMode: .always)))) < 1)
    }

    /// hermes-agent-clients: an editor has its own background over what is behind it, unless told to have none.
    @Test
    func anEditorHasItsOwnBackground() {
        func boxes(_ visibility: Visibility) -> Int {
            renderer(TextEditor(text: .constant("Words")).frame(width: 200, height: 80).scrollContentBackground(visibility)).renderFrame(after: 0).items.filter { $0.kind == .fill && $0.frame[2] == 200 }.count
        }
        #expect(boxes(.automatic) == boxes(.hidden) + 1)
    }

    /// pocketchem: a list's rows are no lower than the environment says.
    @Test
    func aRowsLeastHeightIsTheEnvironments() throws {
        func pitch(_ least: CGFloat) throws -> CGFloat {
            let r = renderer(List { Text("One"); Text("Two") }.environment(\.defaultMinListRowHeight, least))
            return try frame("Two", in: r).minY - frame("One", in: r).minY
        }
        #expect(abs(try pitch(24) - (42 + 1.0 / 3)) < 0.4)
        #expect(abs(try pitch(60) - 60) < 0.4)
    }

    /// combi: a field on `.background.quaternary` is on the grouped grey, as on every level but the first and third.
    @Test
    func aLevelOfTheBackgroundIsDrawn() throws {
        let r = renderer(Color.clear.frame(width: 60, height: 60).background(.background.quaternary))
        let box = try #require(r.renderFrame(after: 0).items.first { $0.kind == .fill && $0.frame[2] == 60 }?.color)
        #expect(abs(box.red - 242.0 / 255) < 0.003 && abs(box.blue - 247.0 / 255) < 0.003, "\(box)")
    }

    /// combi: what is disabled in the label of a button that answers is grey.
    @Test
    func whatIsDisabledInAButtonsLabelIsGrey() throws {
        let r = renderer(Button {} label: { Text("Less").disabled(true) })
        let ink = try #require(r.renderFrame(after: 0).items.first { $0.text == "Less" }?.glyphs?.first?.color)
        #expect(abs(ink.red - ink.blue) < 0.003 && abs(ink.red - 152.0 / 255) < 0.003, "\(ink)")
    }

    /// pocketchem: a header's label has its icon in the header's grey, close to its title.
    @Test
    func aSectionHeadersLabelIsNoRows() throws {
        let r = renderer(List { Section { Text("Row") } header: { Label { Text("Overview") } icon: { Rectangle().frame(width: 20, height: 10) } } })
        let items = r.renderFrame(after: 0).items
        let icon = try #require(items.first { $0.kind == .fill && $0.frame[2] == 20 && $0.frame[3] == 10 }), title = try #require(items.first { $0.text?.lowercased() == "overview" })
        #expect(title.frame[0] - icon.frame[0] - 20 < 10)
        let ink = try #require(icon.color)
        #expect(abs(ink.red - ink.blue) < 0.05, "\(ink)")
    }

    /// WeeklyRecipePlanning, pocketchem: a scroll view that begins under something of its page has the tab bar's background
    /// under it as any other.
    @Test
    func theTabBarHasItsBackgroundOverWhatScrollsUnderALine() {
        func lines(_ rows: Int) -> Int {
            let page = VStack { Text("Above"); ScrollView { ForEach(0 ..< rows, id: \.self) { Text("Row \($0)").frame(height: 40) } } }
            return renderer(TabView { page.tabItem { Text("One") } }).renderFrame(after: 0).items.filter { $0.kind != .text && $0.frame[1] > 780 && $0.frame[2] == 402 }.count
        }
        #expect(lines(40) > lines(2))
    }
}
#endif
