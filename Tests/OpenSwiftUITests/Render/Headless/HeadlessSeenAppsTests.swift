//
//  HeadlessSeenAppsTests.swift
//  OpenSwiftUITests
//
//  What apps recorded on iOS showed (motu's run 52295524309), made small.

#if !canImport(Darwin)
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) import OpenSwiftUI
import Testing

/// An editor whose first words are only there until it is edited, and which return leaves (QRcoder).
private struct Hint: View {
    final class Told { var text = "" }
    let told: Told
    @State private var text = "Enter text"
    @FocusState private var isFocused

    var body: some View {
        TextEditor(text: $text)
            .focused($isFocused)
            .onChange(of: isFocused) { if text == "Enter text" { text = "" } }
            .onChange(of: text) { _, new in
                told.text = new
                if new.last == "\n" {
                    text.removeLast()
                    _HeadlessTextInput.end()
                }
            }
    }
}

/// A count written as a body is worked out (Spiral).
private struct Counted: View {
    @State private var count = 0

    var body: some View {
        VStack {
            Text("Count \(count)")
            GeometryReader { _ in write() }
        }
    }

    private func write() -> Color {
        count = 39
        return .red
    }
}

/// A list already at one of its links' (SwiftUIGraphs).
private struct Opened: View {
    var title: String
    @State private var isActive = true

    var body: some View {
        NavigationView {
            List { NavigationLink("Open", destination: Text("Pushed").navigationTitle(title), isActive: $isActive) }
                .navigationTitle("Graphs of all kinds")
        }
    }
}

private struct Charts: View {
    @State private var isActive = true
    struct Page: View {
        @State private var rows: [Int] = []
        var body: some View {
            GeometryReader { _ in
                VStack { ForEach(rows, id: \.self) { Text("Bar \($0)") }; Text("Pushed"); Spacer() }
                    .navigationTitle("Weight Lifting Volume per Week (kg)")
                    .onAppear { rows = [1, 2, 3] }
            }
        }
    }
    var isPad: Bool { false }
    var body: some View {
        NavigationView {
            List {
                Section(header: HStack { Image(systemName: "waveform.path"); Text("Line Charts") }) {
                    NavigationLink("First", destination: Text("One"))
                    NavigationLink("Second", destination: Text("One"))
                    NavigationLink("Third", destination: Text("One"))
                }
                Section(header: HStack { Image(systemName: "chart.bar.fill"); Text("Bar Charts") }) {
                    NavigationLink("Open", destination: Page(), isActive: $isActive)
                    NavigationLink("Other", destination: Text("Two"))
                }
                Section(header: HStack { Image(systemName: "chart.pie.fill"); Text("Pie Charts") }) {
                    NavigationLink("Pie", destination: Text("Three"))
                    NavigationLink("Ring", destination: Text("Four"))
                }
            }.navigationTitle("SwiftUIGraphs Examples").padding()
            if isPad { Text("Never") }
        }
    }
}

@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessSeenAppsTests {
    private func phone(_ view: some View, touches: Bool = false) -> _HeadlessRenderer {
        _HeadlessNavigation.reset()
        _HeadlessTextInput.reset()
        let r = _HeadlessRenderer(
            rootView: AnyView(view.environment(\._headlessWindow, _HeadlessWindow(
                size: CGSize(width: 402, height: 874), safeArea: EdgeInsets(top: 62, leading: 0, bottom: 34, trailing: 0),
                statusBarHeight: 169.0 / 3
            ))), width: 402, height: 874, scale: 3,
            safeArea: EdgeInsets(top: 62, leading: 0, bottom: 34, trailing: 0), touches: touches
        )
        r.enableAccessibility()
        for _ in 0 ..< 5 { _ = r.render() }
        return r
    }

    private func settle(_ r: _HeadlessRenderer) { for _ in 0 ..< 12 { _ = r.renderFrame(after: 0.1) } }
    private func labels(_ r: _HeadlessRenderer) -> [String] { r.accessibilityNodes().compactMap(\.label) }

    @Test
    func anEditorTypesIntoTheTextAsTheAppChangedIt() throws {
        let told = Hint.Told()
        let r = phone(Hint(told: told))
        let id = try #require(r.accessibilityNodes().first { $0.label == "Enter text" }?.id)
        #expect(r.performAccessibilityAction(on: id))
        settle(r)
        _HeadlessTextInput.insert("mo")
        _HeadlessTextInput.insert("tu")
        settle(r)
        #expect(told.text == "motu")
        _HeadlessTextInput.submit()
        settle(r)
        #expect(told.text == "motu")
        #expect(!_HeadlessTextInput.isEditing)
    }

    @Test
    func aCircleIsAsTallAsItIsWideWhereOneSideIsNotSaid() {
        #expect(Circle().sizeThatFits(ProposedViewSize(width: 256, height: nil)) == CGSize(width: 256, height: 256))
        #expect(Circle().sizeThatFits(ProposedViewSize(width: nil, height: 30)) == CGSize(width: 30, height: 30))
        #expect(Circle().sizeThatFits(.unspecified) == CGSize(width: 10, height: 10))
    }

    @Test
    func aStateWrittenAsABodyIsWorkedOutTakes() {
        let r = phone(Counted())
        settle(r)
        #expect(labels(r).contains("Count 39"))
    }

    @Test(arguments: [true, false])
    func aTitleOverARootWithNoneIsInTheBar(rootHasTitle: Bool) throws {
        let link = NavigationLink("Open") { Text("Details").navigationTitle("Basic") }
        let r = rootHasTitle ? phone(NavigationStack { link.navigationTitle("Root") }) : phone(NavigationStack { link })
        let id = try #require(r.accessibilityNodes().first { $0.label == "Open" }?.id)
        #expect(r.performAccessibilityAction(on: id))
        settle(r)
        let title = try #require(r.accessibilityNodes().first { $0.label == "Basic" })
        #expect((try #require(title.frame)[1] > 97) == rootHasTitle)
    }

    @Test(arguments: ["Short", "Weight Lifting Volume per Week (kg)"])
    func theBackButtonIsTouchedUnderAnyTitle(title: String) {
        let r = phone(Opened(title: title), touches: true)
        settle(r)
        #expect(labels(r).contains("Pushed"))
        let finger = CGPoint(x: 15, y: 79), time = r.currentTime
        r.touch(.began, id: 0, at: finger, time: time)
        _ = r.renderFrame(after: 0.05)
        r.touch(.ended, id: 0, at: finger, time: time + 0.05)
        settle(r)
        #expect(labels(r).contains("Open") && !labels(r).contains("Pushed"), "\(labels(r))")
    }

    /// At rest, the level under the top one is not drawn (iOS takes it out of the window), and it is again once uncovered.
    @Test
    func aCoveredLevelIsNotDrawn() {
        let r = phone(Opened(title: "Short"), touches: true)
        settle(r)
        let texts = { r.render().items.filter { $0.opacity > 0 }.compactMap(\.text) }
        #expect(texts().contains("Pushed") && !texts().contains("Open"), "\(texts())")
        let finger = CGPoint(x: 15, y: 79), time = r.currentTime
        r.touch(.began, id: 0, at: finger, time: time)
        _ = r.renderFrame(after: 0.05)
        r.touch(.ended, id: 0, at: finger, time: time + 0.05)
        // While it moves, both are.
        let moving = (0 ..< 3).map { _ in r.renderFrame(after: 0.03).items.filter { $0.opacity > 0 }.compactMap(\.text) }
        #expect(moving.contains { $0.contains("Pushed") && $0.contains("Open") }, "\(moving)")
        settle(r)
        #expect(!texts().contains("Pushed") && texts().contains("Open"), "\(texts())")
    }

    @Test
    func aRowsLongTextLeavesWhatIsBesideItItsWidth() throws {
        let long = "This is a really long and annoying advertisement I want to get rid off."
        let r = phone(NavigationView { List { NavigationLink(destination: Text("Ad")) {
            Text(long).lineLimit(1)
            Text("Hi")
        } } })
        let texts = r.render().items.filter { $0.text != nil }.map(\.frame)
        try #require(texts.count == 2)
        // 8 apart, the second at the end of the row's content.
        #expect(abs(texts[1][0] - texts[0][0] - texts[0][2] - 8) < 1)
        #expect(texts[0][2] > 260)
    }

    @Test(arguments: [false, true])
    func aLinkInASectionIsLeft(byFinger: Bool) throws {
        let r = phone(Charts(), touches: true)
        settle(r)
        #expect(labels(r).contains("Pushed"))
        let nodes = r.accessibilityNodes()
        if byFinger {
            let at = CGPoint(x: 15, y: 79), time = r.currentTime
            r.touch(.began, id: 0, at: at, time: time)
            _ = r.renderFrame(after: 0.05)
            r.touch(.ended, id: 0, at: at, time: time + 0.05)
        } else {
            let back = try #require(nodes.first { $0.label == "SwiftUIGraphs Examples" })
            #expect(r.performAccessibilityAction(on: back.id))
        }
        settle(r)
        #expect(labels(r).contains("Open") && !labels(r).contains("Pushed"))
    }

    /// A photo's file up to its size, tagged with an orientation: 507 pixels by 1140.
    @Test(arguments: [UInt8(1), 3, 8])
    func aPhotoStoredOnItsSideIsAsWideAsItIsShown(orientation: UInt8) throws {
        let size = orientation < 5 ? CGSize(width: 507, height: 1140) : CGSize(width: 1140, height: 507)
        let tiff: [UInt8] = [0x4D, 0x4D, 0, 42, 0, 0, 0, 8, 0, 1, 0x01, 0x12, 0, 3, 0, 0, 0, 1, 0, orientation, 0, 0, 0, 0, 0, 0]
        let exif: [UInt8] = [0x45, 0x78, 0x69, 0x66, 0, 0] + tiff
        let frame: [UInt8] = [0xFF, 0xC0, 0, 17, 8, 0x04, 0x74, 0x01, 0xFB, 3, 1, 0x22, 0, 2, 0x11, 1, 3, 0x11, 1]
        let bytes = [0xFF, 0xD8, 0xFF, 0xE1, 0, UInt8(exif.count + 2)] + exif + frame
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("photo-\(UUID().uuidString).jpg")
        try Data(bytes).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        #expect(_HeadlessNamedImages.size(file.path, bundle: nil) == size)
    }

    /// Cronica's row of films, and its film's page.
    @Test
    func aLazyRowIsAsTallAsWhatShowsFirst() throws {
        let r = phone(ScrollView {
            VStack(spacing: 0) {
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: 16) {
                        ForEach(0 ..< 3) { index in
                            VStack(spacing: 0) {
                                Color.red.frame(width: 200, height: 300)
                                Text(index == 2 ? "A title that is much longer than its card is wide" : "Short").lineLimit(2)
                            }
                            .frame(width: 200)
                        }
                    }
                }
                Color.blue.frame(height: 10)
            }
        })
        settle(r)
        let items = r.render().items
        let short = try #require(items.first { $0.text == "Short" }).frame
        let under = try #require(items.first { $0.frame[3] == 10 }).frame
        #expect(abs(under[1] - (short[1] + short[3])) < 1, "\(under), \(short)")
    }

    @Test
    func anEmptyPrincipalItemLeavesTheBackButtonItsTitle() throws {
        let r = phone(NavigationStack {
            NavigationLink("Open") {
                Text("Film").navigationTitle("A film's title that is as wide as the bar").navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .principal) { VStack {} } }
            }
            .navigationTitle("Home")
        })
        let open = try #require(r.accessibilityNodes().first { $0.label == "Open" })
        #expect(r.performAccessibilityAction(on: open.id))
        settle(r)
        let texts = r.render().items.filter { $0.opacity > 0 }.compactMap(\.text)
        #expect(texts.contains("Home") && texts.contains("Film"), "\(texts)")
    }

    /// An outline is kept for the path it was made of, not for what that path becomes.
    @Test
    func aPathStrokedAgainAfterItGrewIsStrokedAnew() {
        var line = Path { $0.move(to: .zero); $0.addLine(to: CGPoint(x: 10, y: 0)); $0.addLine(to: CGPoint(x: 10, y: 10)) }
        let style = StrokeStyle(lineWidth: 2)
        let first = line.strokedPath(style).boundingRect
        #expect(line.strokedPath(style).boundingRect == first)
        #expect(line.strokedPath(StrokeStyle(lineWidth: 6)).boundingRect.height > first.height)
        line.addLine(to: CGPoint(x: 10, y: 50))
        #expect(line.strokedPath(style).boundingRect.height > 40)
        #expect(first.height < 20)
    }
}
#endif
