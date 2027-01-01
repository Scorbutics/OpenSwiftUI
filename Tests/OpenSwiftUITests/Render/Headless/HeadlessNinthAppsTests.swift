//
//  HeadlessNinthAppsTests.swift
//  OpenSwiftUITests
//
//  What twenty more apps not seen before asked for, where the oracle's recording of them has it (motu's ios-apps run
//  52938910073, on an iPhone 16 Pro).

#if !canImport(Darwin)
import Foundation
@_spi(Headless) import OpenSwiftUI
import OpenAttributeGraphShims
@_spi(Headless) @testable import OpenSwiftUICore
import Testing

private struct Habit: Hashable { var name: String; var count = 0 }

private final class Habits: ObservableObject { @Published var all = [Habit(name: "Run"), Habit(name: "Read")] }

/// Rows known by their whole value, which the page a row leads to changes.
private struct HabitList: View {
    @StateObject private var habits = Habits()

    var body: some View {
        NavigationView {
            List {
                ForEach(Array(zip(habits.all.indices, habits.all)), id: \.1) { index, habit in
                    NavigationLink(destination: Button("Count") { habits.all[index].count += 1 }) { Text(habit.name) }
                }
            }
        }
    }
}

private struct Filtered: View {
    @State private var isAll = true

    var body: some View {
        VStack(spacing: 0) {
            ScrollView { VStack(spacing: 0) { ForEach(0 ..< (isAll ? 30 : 2), id: \.self) { Text("row \($0)").frame(height: 60) } } }
            Button("Active") { isAll = false }.frame(height: 40)
        }
    }
}

@MainActor
@Suite(.disabled(if: attributeGraphVendor == .oag), .serialized)
struct HeadlessNinthAppsTests {
    private func phone<V: View>(_ view: V) -> _HeadlessRenderer {
        _HeadlessNavigation.reset()
        let safeArea = EdgeInsets(top: 62, leading: 0, bottom: 34, trailing: 0)
        var environment = EnvironmentValues()
        environment._headlessWindow = _HeadlessWindow(
            size: CGSize(width: 402, height: 874), safeArea: safeArea, statusBarHeight: 56 + 1.0 / 3
        )
        let r = _HeadlessRenderer(
            rootView: AnyView(view.environment(\.horizontalSizeClass, .compact)), width: 402, height: 874, scale: 3, safeArea: safeArea, environment: environment, touches: true
        )
        r.enableAccessibility()
        _ = r.render()
        return r
    }

    private func settle(_ r: _HeadlessRenderer) { for _ in 0 ..< 12 { _ = r.renderFrame(after: 0.1) } }

    private func frame(_ label: String, _ r: _HeadlessRenderer) -> CGRect? {
        r.accessibilityNodes().last { $0.label == label }?.frame.map { CGRect(x: $0[0], y: $0[1], width: $0[2], height: $0[3]) }
    }

    private func tap(_ label: String, _ r: _HeadlessRenderer) throws {
        let at = try #require(frame(label, r), "\(r.accessibilityNodes().compactMap(\.label))")
        r.touch(.began, id: 1, at: CGPoint(x: at.midX, y: at.midY), time: r.currentTime)
        _ = r.renderFrame(after: 0.05)
        r.touch(.ended, id: 1, at: CGPoint(x: at.midX, y: at.midY), time: r.currentTime)
        settle(r)
    }

    /// What is drawn as wide as the window at `y`.
    private func fills(at y: CGFloat, _ r: _HeadlessRenderer) -> [_HeadlessSnapshot.Item] {
        r.render().items.filter { $0.frame[2] >= 401 && $0.frame[1] < y && $0.frame[1] + $0.frame[3] > y && $0.frame[3] < 200 && $0.opacity > 0 && ($0.color?.alpha ?? 1) > 0 }
    }

    /// HabitCurrent-SwiftUI-iOS: a tab bar said to be visible has its background over a page that does not scroll.
    @Test
    func aBarsBackgroundIsShownWhereItIsAskedFor() {
        func tabs(_ visibility: Visibility?) -> _HeadlessRenderer {
            phone(TabView { Text("page").toolbarBackground(visibility ?? .automatic, for: .tabBar).tabItem { Text("One") } })
        }
        #expect(fills(at: 850, tabs(nil)).isEmpty)
        #expect(!fills(at: 850, tabs(.visible)).isEmpty)
        let styled = phone(TabView { Text("page").toolbarBackground(.visible, for: .tabBar).toolbarBackground(Color.red, for: .tabBar).tabItem { Text("One") } })
        #expect(fills(at: 850, styled).contains { ($0.color?.red ?? 0) > 0.9 && ($0.color?.green ?? 1) < 0.4 })
        func page(_ visibility: Visibility) -> _HeadlessRenderer {
            phone(NavigationStack { Text("page").navigationTitle("T").navigationBarTitleDisplayMode(.inline).toolbarBackground(visibility, for: .navigationBar) })
        }
        #expect(fills(at: 80, page(.automatic)).isEmpty)
        #expect(!fills(at: 80, page(.visible)).isEmpty)
    }

    /// HabitTracker: counting makes the row another one, and iOS is back at the list.
    @Test
    func whatALinkPushedGoesWithTheLink() throws {
        let r = phone(HabitList())
        try tap("Run", r)
        #expect(frame("Count", r) != nil)
        try tap("Count", r)
        #expect(frame("Count", r) == nil)
        #expect(frame("Read", r) != nil)
    }

    /// todomvc-swiftui: fewer rows than the list was scrolled past are at its top.
    @Test
    func aContentThatShrinksIsScrolledToItsEnd() throws {
        let r = phone(Filtered())
        r.touch(.began, id: 1, at: CGPoint(x: 200, y: 700), time: r.currentTime)
        for i in 1 ... 10 { _ = r.renderFrame(after: 0.02); r.touch(.moved, id: 1, at: CGPoint(x: 200, y: 700 - CGFloat(i) * 40), time: r.currentTime) }
        _ = r.renderFrame(after: 0.3)
        r.touch(.ended, id: 1, at: CGPoint(x: 200, y: 300), time: r.currentTime)
        settle(r)
        #expect(try #require(frame("row 10", r)).minY < 400)
        try tap("Active", r)
        let top = try #require(frame("row 0", r)).midY
        #expect(abs(top - 92) < 1)
    }

    /// Geocache-ios-project: a stack in another's page, its own bar hidden, keeps clear of that one's.
    @Test
    func aStackWithoutABarIsUnderTheOneAroundIt() throws {
        let r = phone(NavigationView {
            NavigationView { Text("inner").navigationBarHidden(true) }.navigationTitle("Outer").navigationBarTitleDisplayMode(.inline)
        })
        // Between the bar's end, about 99⅓, and the home indicator's 34.
        #expect(abs(try #require(frame("inner", r)).midY - (99.3 + 840) / 2) < 2)
    }

    /// Geocache-ios-project's keyboard has no suggestions beside a field for a password and one to repeat it; LucyPlanner's is the window's.
    @Test
    func theKeyboardIsTheWindowsAndHasNoSuggestionsBesideAPassword() throws {
        _HeadlessTextInput.reset()
        _HeadlessTextInput.showsKeyboard = true
        defer { _HeadlessTextInput.showsKeyboard = false; _HeadlessTextInput.reset() }
        func keyboard(_ view: some View) throws -> (height: CGFloat, frame: CGRect) {
            let r = phone(view)
            try tap("Name", r)
            let height = _HeadlessTextInput.keyboardHeight
            let ground = r.render().items.filter { $0.text == nil && abs($0.frame[3] - height) < 1 }.last?.frame ?? [0, 0, 0, 0]
            _HeadlessTextInput.end()
            return (height, CGRect(x: ground[0], y: ground[1], width: ground[2], height: ground[3]))
        }
        defer { _HeadlessTextInput.reset() }
        #expect(try keyboard(VStack { TextField("Name", text: .constant("")); SecureField("Password", text: .constant("")); SecureField("Again", text: .constant("")) }).height == 291)
        _HeadlessTextInput.reset()
        let wide = try keyboard(TextField("Name", text: .constant("")).frame(minWidth: 1100, minHeight: 1000))
        #expect(wide.height == 336)
        #expect(wide.frame == CGRect(x: 0, y: 538, width: 402, height: 336))
    }

    /// SetupRush: a narrow font takes its own room, its letters drawn that much narrower.
    @Test
    func aNarrowFontIsDrawnNarrow() throws {
        let table = #"""
        {"characters": "AB", "ascent": 0.8, "descent": 0.2, "capHeight": 0.7,
         "faces": [{"design": "default", "weight": 0, "italic": false, "sizes": [17], "advances": [[6000, 8000]], "tracking": [], "display": []},
                   {"design": "default", "weight": 0, "italic": false, "width": -0.2, "sizes": [17], "advances": [[4000, 6000]], "tracking": [], "display": []}],
         "kerns": [], "styles": {}}
        """#
        SystemFontMetrics.current = try JSONDecoder().decode(SystemFontMetrics.self, from: Data(table.utf8))
        defer { SystemFontMetrics.current = nil }
        func item(_ width: Font.Width) throws -> _HeadlessSnapshot.Item {
            let r = _HeadlessRenderer(rootView: AnyView(Text("AB").font(.system(size: 20).width(width)).fixedSize()), width: 400, height: 400, scale: 1)
            return try #require(r.render().items.first { $0.text != nil })
        }
        let normal = try item(.standard), narrow = try item(.init(-0.2))
        #expect(normal.frame[2] == 28)
        #expect(narrow.frame[2] == 20)
        #expect(normal.glyphs?.allSatisfy { $0.stretch == nil } == true)
        #expect(narrow.glyphs?.allSatisfy { abs(($0.stretch ?? 1) - 10.0 / 14) < 0.001 } == true)
    }
}
#endif
