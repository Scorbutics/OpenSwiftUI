//
//  HeadlessAppRootTests.swift
//  OpenSwiftUITests

#if !canImport(Darwin)
import Foundation
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
@_spi(Headless) import OpenSwiftUI
import Testing

private final class Store: ObservableObject {
    nonisolated(unsafe) static var made = 0
    nonisolated(unsafe) static weak var last: Store?
    @Published var opened = false
    init() { Store.made += 1; Store.last = self }
}

private struct Opening: App {
    @StateObject var store = Store()

    var body: some Scene {
        WindowGroup {
            if store.opened { Text("Opened") } else { Text("Opening") }
        }
    }
}

// The headless host runs a whole view graph: OpenAttributeGraph cannot yet.
@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessAppRootTests {
    /// The app's own state object is kept, and a change to it draws the window again.
    @Test
    func aChangeToTheAppsStateObjectUpdatesItsWindow() throws {
        Store.made = 0
        var texts: [Bool] = []
        let root = _HeadlessAppRoot(app: Opening()) { scenes in
            // The store as the app's body read it: installed, or a new one at each look.
            _ = scenes
            texts.append(Store.last?.opened ?? false)
            return AnyView(Text(Store.last?.opened == true ? "Opened" : "Opening"))
        }
        let renderer = _HeadlessRenderer(rootView: AnyView(root), width: 200, scale: 1)
        #expect(renderer.render().items.contains { $0.text == "Opening" })
        let store = try #require(Store.last)
        store.opened = true
        #expect(renderer.render().items.contains { $0.text == "Opened" })
        #expect(Store.last === store && Store.made == 1)
        #expect(texts == [false, true])
    }
}
#endif
