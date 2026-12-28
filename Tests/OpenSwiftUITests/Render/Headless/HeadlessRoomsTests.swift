//
//  HeadlessRoomsTests.swift
//  OpenSwiftUITests
//
//  What a page is in, where iOS has it (motu's Rooms, Night and Places, ios-apps runs 52219247254 and 52224904988, on an iPhone 16 Pro).

#if !canImport(Darwin)
import Foundation
@_spi(Headless) import OpenSwiftUI
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
import Testing

@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessRoomsTests {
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

    private func labels(_ renderer: _HeadlessRenderer) -> [String] {
        _ = renderer.render()
        return renderer.accessibilityNodes().compactMap(\.label)
    }

    private func frame(_ label: String, in renderer: _HeadlessRenderer) throws -> CGRect {
        _ = renderer.render()
        let nodes = renderer.accessibilityNodes()
        let f = try #require(nodes.last { $0.label == label }?.frame, "\(nodes.compactMap(\.label))")
        return CGRect(x: f[0], y: f[1], width: f[2], height: f[3])
    }

    private func tap(_ label: String, in renderer: _HeadlessRenderer) throws {
        let id = try #require(renderer.accessibilityNodes().last { $0.label == label && $0.actionable }?.id)
        #expect(renderer.performAccessibilityAction(on: id))
        _ = renderer.renderFrame(after: 0.5)
    }

    @Test
    func tabsPastFiveAreBehindMore() throws {
        let names = ["One", "Two", "Three", "Four", "Five", "Six", "Seven"]
        let renderer = renderer(TabView {
            ForEach(names, id: \.self) { name in Text("Page \(name)").tabItem { Text(name) } }
        })
        #expect(labels(renderer).contains("Four") && !labels(renderer).contains("Five"))
        #expect(abs(try frame("More", in: renderer).minX - 324) < 0.5)
        try tap("More", in: renderer)
        #expect(!labels(renderer).contains("Page One"))
        try tap("Six", in: renderer)
        // Under the bar that goes back to the list.
        #expect(abs(try frame("Page Six", in: renderer).midY - 445.67) < 0.5)
        try tap("Two", in: renderer)
        #expect(labels(renderer).contains("Page Two") && !labels(renderer).contains("Page Six"))
    }

    @Test
    func aSheetOfSeveralViewsIsAColumn() throws {
        struct Page: View {
            @State private var isShown = true
            var body: some View {
                Text("Under").sheet(isPresented: $isShown) {
                    Text("At the top")
                    Spacer()
                    Text("Middle")
                    Spacer()
                }
            }
        }
        let renderer = renderer(Page())
        #expect(abs(try frame("At the top", in: renderer).minY - 72) < 0.5)
        #expect(try frame("Middle", in: renderer).minY > 400)
    }

    @Test
    func theAccentOfAnAccentIsTheDefault() {
        var environment = EnvironmentValues()
        environment.accentColor = .orange
        environment.accentColor = .accentColor
        #expect(environment.accentColor == nil)
    }

    @Test
    func aListsRowsAreDarkInADarkWindow() throws {
        let renderer = renderer(List {
            Text("First")
            Text("Second")
            Text("Third")
        }.preferredColorScheme(.dark))
        for _ in 0 ..< 4 { _ = renderer.renderFrame(after: 0.05) }
        let boxes = renderer.render().items.filter { $0.text == nil && $0.color?.alpha == 1 && $0.frame[2] == 362 }
        #expect(boxes.count >= 3 && boxes.allSatisfy { $0.color!.red < 0.2 }, "\(boxes.map { ($0.frame, $0.color!.red) })")
    }

    @Test
    func aColorFollowsTheSchemeItIsIn() throws {
        // The scheme preferred comes after a first frame in the window's own.
        let color = Color(_headlessSystem: "secondarySystemGroupedBackground")!
        let renderer = renderer(color.frame(width: 50, height: 50).preferredColorScheme(.dark))
        let box = try #require(renderer.render().items.last { $0.frame[2] == 50 })
        #expect(box.color!.red < 0.2)
    }

    /// Places' menus: where the control is, where its first and last rows are.
    @Test(arguments: [
        (CGPoint(x: 40, y: 300), CGPoint(x: 13.7, y: 322.7), CGFloat(410.7)),
        (CGPoint(x: 230, y: 300), CGPoint(x: 8, y: 322.7), 410.7),
        (CGPoint(x: 310, y: 300), CGPoint(x: 86.7, y: 322.7), 410.7),
        (CGPoint(x: 201, y: 380), CGPoint(x: 76, y: 402.7), 490.7),
        (CGPoint(x: 201, y: 460), CGPoint(x: 76, y: 394), 306),
        (CGPoint(x: 201, y: 740), CGPoint(x: 76, y: 674), 586),
    ])
    func aMenuIsWhereItsControlIs(control: CGPoint, first: CGPoint, last: CGFloat) throws {
        let renderer = renderer(
            Menu("X0") { Button("First") {}; Button("Second") {}; Button("Third") {} }
                .position(x: control.x, y: control.y)
                .ignoresSafeArea()
        )
        try tap("X0", in: renderer)
        let row = try frame("First", in: renderer)
        #expect(abs(row.minX - first.x) < 1 && abs(row.minY - first.y) < 1, "\(row)")
        #expect(abs(try frame("Third", in: renderer).minY - last) < 1)
    }

    @Test
    func aSwitchSaysItIsOne() throws {
        struct Page: View {
            @State private var isOn = false
            var body: some View { Form { Toggle("Loud", isOn: $isOn) } }
        }
        let renderer = renderer(Page())
        let node = try #require(renderer.accessibilityNodes().first { $0.label == "Loud" })
        #expect(node.traits.contains("toggle"))
        try tap("Loud", in: renderer)
        #expect(renderer.accessibilityNodes().first { $0.label == "Loud" }?.value == "1")
    }
}
#endif
