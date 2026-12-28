//
//  HeadlessNavigationPathTests.swift
//  OpenSwiftUITests

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) import OpenSwiftUI
import Testing

private enum Segment: Hashable, Codable {
    case dog(Int)
    case toy(String)
}

struct NavigationPathSaved: Hashable, Codable {
    var id: Int
}

private final class Model: ObservableObject {
    @Published var path: [Segment] = []
    @Published var erased = NavigationPath()
}

private struct Destination: View {
    var segment: Segment
    var again: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack {
            switch segment {
            case let .dog(id): Text("Dog \(id)")
            case let .toy(name): Text("Toy \(name)")
            }
            NavigationLink("Toy", value: Segment.toy("ball"))
            Button("Close") { dismiss() }
            Button("Home") { again() }
        }
    }
}

private struct ByArray: View {
    @ObservedObject var model: Model

    var body: some View {
        NavigationStack(path: $model.path.animation(.linear(duration: 0))) {
            VStack {
                Text("Path \(model.path.count)")
                NavigationLink("Dog", value: Segment.dog(1))
            }
            .navigationDestination(for: Segment.self) { Destination(segment: $0) { model.path = [] } }
        }
    }
}

private struct ByPath: View {
    @ObservedObject var model: Model

    var body: some View {
        NavigationStack(path: $model.erased) {
            VStack {
                Text("Path \(model.erased.count)")
                NavigationLink("Dog", value: Segment.dog(1))
                NavigationLink("Number", value: 7)
            }
            .navigationDestination(for: Segment.self) { Destination(segment: $0) { model.erased = .init() } }
            .navigationDestination(for: Int.self) { Text("Number \($0)") }
        }
    }
}

// The headless host runs a whole view graph: OpenAttributeGraph cannot yet.
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessNavigationPathTests {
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
    func aValueLinkAppendsToTheAppsPathAndShowsItsDestination() {
        let model = Model()
        let r = renderer(ByArray(model: model))
        press("Dog", in: r)
        #expect(model.path == [.dog(1)])
        #expect(labels(r).contains("Dog 1"))
        press("Toy", in: r)
        #expect(model.path == [.dog(1), .toy("ball")])
        #expect(labels(r).contains("Toy ball"))
    }

    /// The recording of memorize21 (run 52244870549): the game goes on after its information sheet is closed.
    @Test
    func aPushedPageKeepsTheModelMadeInItsDestinationAsASheetComesAndGoes() {
        final class Game: ObservableObject {
            static var made = 0
            let number: Int
            init() { Self.made += 1; number = Self.made }
        }
        struct Page: View {
            @ObservedObject var game: Game
            @State private var isShown = false
            var body: some View {
                Text("Game \(game.number)")
                Button("Info") { isShown = true }
                    .sheet(isPresented: $isShown) { Button("Done") { isShown = false } }
            }
        }
        let r = renderer(NavigationStack {
            NavigationLink("Play", value: 1).navigationDestination(for: Int.self) { _ in Page(game: Game()) }
        })
        press("Play", in: r)
        let first = labels(r).first { $0.hasPrefix("Game") }
        #expect(first != nil)
        press("Info", in: r)
        press("Done", in: r)
        _ = r.renderFrame(after: 1)
        #expect(labels(r).first { $0.hasPrefix("Game") } == first)
    }

    @Test
    func dismissingOrGoingBackShortensTheAppsPath() {
        let model = Model()
        let r = renderer(ByArray(model: model))
        press("Dog", in: r)
        press("Toy", in: r)
        press("Close", in: r)
        #expect(model.path == [.dog(1)])
        #expect(labels(r).contains("Dog 1"))
        #expect(_HeadlessNavigation.back())
        _ = r.renderFrame(after: 0.5)
        #expect(model.path.isEmpty)
        #expect(labels(r).contains("Path 0"))
    }

    @Test
    func thePathTheAppSetsIsShown() {
        let model = Model()
        model.path = [.dog(3)]
        let r = renderer(ByArray(model: model))
        #expect(labels(r).contains("Dog 3"))
        model.path = [.dog(3), .toy("rope")]
        #expect(labels(r).contains("Toy rope"))
        model.path = [.dog(4)]
        #expect(labels(r).contains("Dog 4"))
        #expect(model.path == [.dog(4)])
        press("Home", in: r)
        #expect(model.path.isEmpty)
        #expect(labels(r).contains("Path 0"))
    }

    @Test
    func aNavigationPathTakesValuesOfSeveralTypes() {
        let model = Model()
        let r = renderer(ByPath(model: model))
        press("Number", in: r)
        #expect(labels(r).contains("Number 7"))
        #expect(model.erased.count == 1)
        model.erased.append(Segment.dog(2))
        #expect(labels(r).contains("Dog 2"))
        model.erased.removeLast(2)
        #expect(labels(r).contains("Path 0"))
    }

    @Test
    func aStackGivenNoPathKeepsItsOwn() {
        let r = renderer(NavigationStack {
            NavigationLink("Open", value: 5).navigationDestination(for: Int.self) { Text("Five \($0)") }
        })
        press("Open", in: r)
        #expect(labels(r).contains("Five 5"))
    }

    @Test
    func theBottomBarShowsItsItemsAndTheTopOneAnItemThatAppearsLater() throws {
        final class Editing: ObservableObject { @Published var isOn = false }
        struct Screen: View {
            @ObservedObject var editing: Editing
            var body: some View {
                Text(editing.isOn ? "Editing" : "Body").toolbar {
                    if editing.isOn {
                        ToolbarItem(placement: .navigationBarTrailing) { Button("Delete") {} }
                    }
                    ToolbarItemGroup(placement: .bottomBar) {
                        Spacer()
                        Button("Compose") {}
                    }
                }
            }
        }
        let editing = Editing()
        let r = renderer(NavigationStack { Screen(editing: editing) })
        #expect(!labels(r).contains("Delete"))
        let compose = try #require(r.accessibilityNodes().first { $0.label == "Compose" }?.frame)
        #expect(compose[1] > 780)
        #expect(compose[0] + compose[2] > 340)
        editing.isOn = true
        _ = r.renderFrame(after: 0.1)
        #expect(labels(r).contains("Delete"))
        let delete = try #require(r.accessibilityNodes().first { $0.label == "Delete" }?.frame)
        #expect(delete[1] < 60)
    }

    /// The oracle (motu's `ToolbarItemPlacement.bottomBar` case, capture 50951040719).
    @Test
    func aLoneItemIsInTheMiddleOfTheBottomBar() throws {
        let r = renderer(NavigationStack { Text("Body").toolbar { ToolbarItem(placement: .bottomBar) { Text("Item") } } })
        let item = try #require(r.accessibilityNodes().first { $0.label == "Item" }?.frame)
        #expect(abs(item[0] + item[2] / 2 - 195) < 1)
    }

    @Test
    func aSavedPathIsReadBack() throws {
        var path = NavigationPath([NavigationPathSaved(id: 1)])
        path.append(7)
        // By their types' names, which a private type has not.
        let saved = try JSONEncoder().encode(try #require(path.codable))
        #expect(NavigationPath(try JSONDecoder().decode(NavigationPath.CodableRepresentation.self, from: saved)) == path)
        struct Plain: Hashable {}
        path.append(Plain())
        #expect(path.codable == nil)
    }
}
#endif
