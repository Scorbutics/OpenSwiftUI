//
//  HeadlessListEditingTests.swift
//  OpenSwiftUITests
//
//  A menu opened, a list edited, a row whose link is hidden, and a presentation dismissed the older way:
//  what each does, as documented (their looks are not measured).

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) import OpenSwiftUI
import Testing

private struct Sheeted: View {
    @State private var shows = false

    var body: some View {
        VStack {
            Button("Show") { shows = true }
            Text(shows ? "Shown" : "Not shown")
        }
        .sheet(isPresented: $shows) { Older() }
        .environmentObject(Shared())
        .environment(\.lineLimit, 7)
    }
}

private final class Shared: ObservableObject { var name = "shared" }

private struct Older: View {
    @Environment(\.presentationMode) private var presentationMode
    @Environment(\.lineLimit) private var lineLimit
    @EnvironmentObject private var shared: Shared

    var body: some View {
        VStack {
            Text("Inherited \(lineLimit ?? 0) \(shared.name)")
            Button("Close") { presentationMode.wrappedValue.dismiss() }
        }
    }
}

private struct Menus: View {
    @State private var chosen = "none"
    @State private var size = "Small"
    @State private var flag = false

    var body: some View {
        VStack {
            Text("Chosen \(chosen), \(size), \(flag ? "on" : "off")")
            Menu("Actions") {
                Button("Copy") { chosen = "copy" }
                Section("Danger") {
                    Button("Erase", role: .destructive) { chosen = "erase" }
                }
                Toggle("Flag", isOn: $flag)
                Picker("Size", selection: $size) {
                    ForEach(["Small", "Large"], id: \.self) { Text($0) }
                }
                Menu("More") {
                    Button("Share") { chosen = "share" }
                }
            }
            Picker("Menu size", selection: $size) {
                ForEach(["Small", "Large", "Huge"], id: \.self) { Text($0) }
            }
            .pickerStyle(.menu)
        }
    }
}

private struct Edited: View {
    @State private var rows = ["One", "Two", "Three"]
    @State private var followed: String?

    var body: some View {
        NavigationView {
            List {
                ForEach(rows, id: \.self) { row in
                    ZStack {
                        Text(row)
                        NavigationLink(destination: Text("Page \(row)")) { EmptyView() }.opacity(0)
                    }
                }
                .onDelete { rows.remove(atOffsets: $0) }
            }
            .navigationTitle("Rows")
            .toolbar { EditButton() }
        }
    }
}

private struct Tagged: View {
    @State private var selection: Int?

    var body: some View {
        NavigationView {
            VStack {
                NavigationLink(destination: Text("Page two"), tag: 2, selection: $selection) { Text("Two") }
                Button("Choose") { selection = 2 }
                Text("Selected \(selection ?? 0)")
            }
        }
    }
}

private final class Permission: ObservableObject {
    @Published var asks = false
    @Published var ticks = 0
}

/// An alert its model asks for, on a view that changes meanwhile; and an action sheet, the older way.
private struct Asking: View {
    @StateObject private var model = Permission()
    @State private var sheet = false
    @State private var acted = "nothing"

    var body: some View {
        VStack {
            Text("Ticks \(model.ticks), \(acted)")
            Button("Start") {
                model.asks = true
                model.ticks += 1
            }
            Button("Choose") { sheet = true }
        }
        .alert(isPresented: $model.asks) {
            Alert(
                title: Text("Allow?"),
                primaryButton: .default(Text("Settings")) { model.ticks += 1 },
                secondaryButton: .cancel(Text("Ignore"))
            )
        }
        .actionSheet(isPresented: $sheet) {
            ActionSheet(title: Text("Which"), message: Text("Pick one"), buttons: [
                .default(Text("First")) { acted = "first" }, .cancel(),
            ])
        }
        .environment(\.horizontalSizeClass, .compact)
    }
}

// The headless host runs a whole view graph: OpenAttributeGraph cannot yet.
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessListEditingTests {
    private func renderer(_ view: some View) -> _HeadlessRenderer {
        let renderer = _HeadlessRenderer(
            rootView: AnyView(view), width: 402, height: 874, scale: 3,
            safeArea: EdgeInsets(top: 62, leading: 0, bottom: 34, trailing: 0), touches: true
        )
        renderer.enableAccessibility()
        _ = renderer.render()
        settle(renderer)
        return renderer
    }

    private func settle(_ renderer: _HeadlessRenderer) {
        for _ in 0 ..< 90 { _ = renderer.renderFrame(after: 0.016) }
        _ = renderer.render()
    }

    private func labels(_ renderer: _HeadlessRenderer) -> [String] {
        renderer.accessibilityNodes().compactMap(\.label)
    }

    /// Touches the middle of the drawn text.
    private func touch(_ text: String, in renderer: _HeadlessRenderer) throws {
        let item = try #require(
            renderer.renderFrame(after: 0).items.last { $0.text == text },
            "no \(text) in \(renderer.renderFrame(after: 0).items.compactMap(\.text))"
        )
        let point = CGPoint(x: item.frame[0] + item.frame[2] / 2, y: item.frame[1] + item.frame[3] / 2)
        renderer.touch(.began, id: 1, at: point)
        _ = renderer.renderFrame(after: 0.05)
        renderer.touch(.ended, id: 1, at: point)
        settle(renderer)
    }

    private func press(_ label: String, in renderer: _HeadlessRenderer) throws {
        let id = try #require(
            renderer.accessibilityNodes().first { $0.label == label && $0.actionable }?.id, "no \(label) in \(labels(renderer))"
        )
        #expect(renderer.performAccessibilityAction(on: id))
        settle(renderer)
    }

    @Test
    func aSheetIsDismissedThroughItsPresentationMode() throws {
        let renderer = renderer(Sheeted())
        try touch("Show", in: renderer)
        #expect(labels(renderer).contains("Inherited 7 shared"))
        try touch("Close", in: renderer)
        #expect(labels(renderer).contains("Not shown"))
    }

    @Test
    func aMenuOpensActsAndCloses() throws {
        let renderer = renderer(Menus())
        try touch("Actions", in: renderer)
        #expect(["Copy", "Danger", "Erase", "Flag", "Small", "Large", "More"].allSatisfy(labels(renderer).contains), "\(labels(renderer))")
        try touch("Erase", in: renderer)
        #expect(labels(renderer).contains("Chosen erase, Small, off"))
        #expect(!labels(renderer).contains("Copy"))
        try touch("Actions", in: renderer)
        try touch("Flag", in: renderer)
        try touch("Actions", in: renderer)
        try touch("Large", in: renderer)
        #expect(labels(renderer).contains("Chosen erase, Large, on"))
        try touch("Actions", in: renderer)
        try touch("More", in: renderer)
        try touch("Share", in: renderer)
        #expect(labels(renderer).contains("Chosen share, Large, on"))
    }

    @Test
    func aMenuPickerOpensItsOptions() throws {
        let renderer = renderer(Menus())
        try touch("Small", in: renderer)
        try touch("Huge", in: renderer)
        #expect(labels(renderer).contains("Chosen none, Huge, off"))
    }

    @Test
    func anEditedListDeletesARow() throws {
        let renderer = renderer(Edited())
        try touch("Edit", in: renderer)
        #expect(labels(renderer).contains("Done"))
        try press("Remove", in: renderer)
        try touch("Delete", in: renderer)
        #expect(!labels(renderer).contains("One"), "\(labels(renderer))")
        #expect(labels(renderer).contains("Two"))
        try touch("Done", in: renderer)
        #expect(!labels(renderer).contains("Remove"))
    }

    @Test
    func aRowFollowsItsClearLink() throws {
        let renderer = renderer(Edited())
        try touch("Two", in: renderer)
        #expect(labels(renderer).contains("Page Two"), "\(labels(renderer))")
        // As a screen reader does.
        let read = self.renderer(Edited())
        try press("Two", in: read)
        #expect(labels(read).contains("Page Two"), "\(labels(read))")
    }

    @Test
    func anAlertItsModelAsksForIsDismissed() throws {
        let renderer = renderer(Asking())
        try press("Start", in: renderer)
        #expect(labels(renderer).contains("Allow?"))
        try press("Ignore", in: renderer)
        #expect(labels(renderer).contains("Ticks 1, nothing"), "\(labels(renderer))")
        try press("Start", in: renderer)
        try press("Settings", in: renderer)
        #expect(labels(renderer).contains("Ticks 3, nothing"), "\(labels(renderer))")
    }

    /// A two-button alert is as tall as its buttons, not as the window.
    @Test
    func anAlertsTwoButtonsAreARow() throws {
        let renderer = renderer(Asking())
        try press("Start", in: renderer)
        settle(renderer)
        let button = try #require(renderer.accessibilityNodes().first { $0.label == "Ignore" }?.frame)
        #expect(button[3] == 44)
    }

    /// A bar item as wide as the screen does not widen the page under the bar.
    @Test
    func aWideBarItemLeavesThePageItsWidth() throws {
        let renderer = renderer(NavigationView {
            GeometryReader { Text("Wide \(Int($0.size.width))") }
                .navigationBarItems(leading: Text("Item").frame(width: 402))
                .navigationBarTitle("Title", displayMode: .inline)
        }.environment(\.horizontalSizeClass, .compact))
        settle(renderer)
        #expect(labels(renderer).contains("Wide 402"), "\(labels(renderer))")
    }

    /// Drawn live from its first frame, a view never sees a window of no size.
    @Test
    func theFirstLiveFrameHasTheWindowsSize() {
        var widths: [CGFloat] = []
        let renderer = _HeadlessRenderer(
            rootView: AnyView(NavigationView {
                GeometryReader { proxy in
                    let _ = widths.append(proxy.size.width)
                    Text("Page")
                }
                .navigationBarTitle("Title", displayMode: .inline)
            }),
            width: 402, height: 874, scale: 3
        )
        _ = renderer.renderFrame(after: 0)
        #expect(!widths.isEmpty && widths.allSatisfy { $0 == 402 }, "\(widths)")
    }

    /// Pages keep clear of the navigation bar, and follow a finger; the index turns them too.
    @Test
    func pagesAreSwipedAndTurned() throws {
        let renderer = renderer(NavigationStack {
            TabView {
                ForEach(1 ..< 4) { page in Text("Page \(page)").frame(maxHeight: .infinity, alignment: .top) }
            }
            .tabViewStyle(.page)
            .navigationTitle("Guide")
            .navigationBarTitleDisplayMode(.inline)
        })
        func shown() -> [String] { labels(renderer).filter { $0.hasPrefix("Page") } }
        #expect(shown() == ["Page 1", "Page 1 of 3"])
        #expect(abs(try #require(renderer.render().items.first { $0.text == "Page 1" }).frame[1] - 44) < 0.01)
        renderer.touch(.began, id: 1, at: CGPoint(x: 350, y: 400), time: renderer.currentTime)
        for x in stride(from: 330, through: 90, by: -20) {
            _ = renderer.renderFrame(after: 0.016)
            renderer.touch(.moved, id: 1, at: CGPoint(x: x, y: 400), time: renderer.currentTime)
        }
        _ = renderer.renderFrame(after: 0.016)
        renderer.touch(.ended, id: 1, at: CGPoint(x: 90, y: 400), time: renderer.currentTime)
        settle(renderer)
        #expect(shown() == ["Page 2", "Page 2 of 3"])
        try press("Page 2 of 3", in: renderer)
        settle(renderer)
        #expect(shown() == ["Page 3", "Page 3 of 3"])
    }

    /// The back button says what the title leaves room for.
    @Test(arguments: [("Short", "Cycling Statistics"), ("A much longer title", "Back")])
    func aBackButtonMakesRoomForTheTitle(title: String, back: String) throws {
        let renderer = renderer(NavigationStack {
            NavigationLink("Go") { Text("Page").navigationTitle(title).navigationBarTitleDisplayMode(.inline) }
                .navigationTitle("Cycling Statistics")
        })
        try press("Go", in: renderer)
        settle(renderer)
        let texts = renderer.render().items.compactMap(\.text)
        #expect(texts.contains(title) && texts.contains(back), "\(texts)")
    }

    @Test
    func anActionSheetIsShownAndActs() throws {
        let renderer = renderer(Asking())
        try press("Choose", in: renderer)
        #expect(["Which", "Pick one", "First", "Cancel"].allSatisfy(labels(renderer).contains), "\(labels(renderer))")
        try press("First", in: renderer)
        #expect(labels(renderer).contains("Ticks 0, first"), "\(labels(renderer))")
    }

    @Test
    func aLinkIsActiveWhileItsTagIsSelected() throws {
        let renderer = renderer(Tagged())
        try touch("Choose", in: renderer)
        #expect(labels(renderer).contains("Page two"))
    }

    /// A row of a title and its link over posters that are each a link: read one by one, each its own button (motu's
    /// recording of Movies, run 52689017566). With one link, the row is it.
    @Test
    func aRowOfSeveralLinksIsReadLinkByLink() throws {
        let renderer = renderer(NavigationStack {
            List {
                VStack {
                    HStack { Text("Recent"); NavigationLink("See more") { Text("All") } }
                    ScrollView(.horizontal) { HStack { ForEach(["Tenet", "Ava"], id: \.self) { name in NavigationLink(name) { Text("About \(name)") } } } }
                }
                HStack { Text("Alone"); NavigationLink("Follow") { Text("Followed") } }
            }
        })
        let nodes = renderer.accessibilityNodes()
        #expect(nodes.filter(\.actionable).compactMap(\.label).prefix(3) == ["See more", "Tenet", "Ava"], "\(nodes.map { ($0.label, $0.actionable) })")
        #expect(nodes.contains { $0.label == "Recent" && !$0.actionable })
        #expect(nodes.filter { $0.label?.contains("Follow") == true || $0.label?.contains("Alone") == true }.count == 1)
        try touch("Tenet", in: renderer)
        #expect(labels(renderer).contains("About Tenet"))
    }

    /// What is searched for can be cleared while the field is not edited (motu's recording of iTunesClone, run 52689017566).
    @Test
    func aSearchWithTextCanBeCleared() throws {
        func words(_ text: String) -> [String] {
            labels(renderer(NavigationStack { List { Text("Row") }.navigationTitle("Songs").searchable(text: .constant(text)) }))
        }
        #expect(words("Metallica").contains("Clear text") && !words("").contains("Clear text"), "\(words("Metallica"))")
    }
}
#endif
